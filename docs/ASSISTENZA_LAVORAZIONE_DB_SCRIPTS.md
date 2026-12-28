# Assistenza tecnica: script dell'accettazione e della lavorazione (GESTIONALE-ASSISTENZA-3)

[Assistenza tecnica](KEEPSTORE_GESTIONALE_ASSISTENZA_TECNICA.md): accettazione, numero assegnato al salvataggio, prezzi scritti al momento, lavori, ricambi e spese in un solo elenco, cambio dell'importo. Si esegue **dopo** gli [script della fase 1](ASSISTENZA_DB_SCRIPTS.md), una volta sola, prima del rilascio del gestionale con la schermata nuova. Le maschere di oggi continuano a funzionare.

**Stato:** provato sul LAB con `Tools/Test-AssistenzaLavoraDb.ps1`. **Da eseguire** su `taikun`. Aggiornato il 28/12/2026 (quarta versione: interventi dal cliente e tariffario, nota da 500 lettere, note sull'oggetto, marca e modello nuovi): sostituisce le versioni precedenti e si esegue per intero anche dove una di quelle fosse già stata eseguita; se il verify non dice `OK`, manca questa versione. Va eseguito **prima** dello script della consegna, mai dopo: se quello è già stato eseguito, questo si ferma da solo con `KEEPSTORE_STOP_CONSEGNA_GIA_ESEGUITA` e non scrive niente.

## 1. Come si esegue

1. Chiudere i gestionali su tutti i PC.
2. In SQLyog collegarsi a `taikun` **con l'utente `ks_taikun`**, mai `ADMINROOT`. Attivare «Halt on error».
3. Eseguire, uno alla volta e nell'ordine: **preflight** (sola lettura), **forward**, **routine**, **verify** (sola lettura). Ognuno finisce con `ASSISTENZA_LAVORA_..._OK`; con `STOP` o un errore `KEEPSTORE_STOP...` fermarsi e mandare a Claude quello che si vede.
4. Gli altri database si allineano da `taikun` col programma di allineamento.

Il **rollback** rimette tutto com'era, ma si rifiuta se la lavorazione nuova e gia stata usata.

## 2. Campi nuovi (dichiarazione)

| Tabella | Campo | Tipo | Predefinito | NULL | Significato |
|---|---|---|---|---|---|
| `schedadocumenti` | `Tipo` | `tinyint` | `0` | no | 0 riga del programma di prima, 1 lavoro, 2 ricambio, 3 spesa. |
| `schedadocumenti` | `CostoInterno` | `decimal(10,2)` | `NULL` | si | Quanto costa a noi; non va mai al cliente. |
| `schedadocumenti` | `Minuti` | `int` | `NULL` | si | Minuti di lavoro. |
| `schedadocumenti` | `Data` | `datetime` | `NULL` | si | Quando la riga e stata scritta. |
| `schedadocumenti` | `OperatoriId` | `int` | `0` | no | Chi l ha scritta. |
| `schedelavorazione` | `NotaInterna` | `varchar(255)` | `NULL` | si | Nota per il laboratorio: non va nel riepilogo per il cliente (quella per il cliente resta in Motivazione). |
| `schedeinterventoin` | `Collaudo` | `text` | `NULL` | si | Esito dei controlli fatti prima di segnare pronta. |
| `schedadocumenti` | `DaPrezzare` | `tinyint` | `0` | no | 1 = riga scritta dal tecnico senza prezzo: lo mette il banco. |
| `schedelavorazione` | `RigaId` | `int` | `NULL` | si | La riga di schedadocumenti scritta con questo passo. |
| `schedelavorazione` | `ImportoPrima` | `decimal(12,2)` | `NULL` | si | Cifra pattuita prima del cambio. |
| `schedelavorazione` | `ImportoDopo` | `decimal(12,2)` | `NULL` | si | Cifra pattuita dopo il cambio; il motivo sta in NotaInterna. |
| `schedelavorazione` | `ModoConsenso` | `tinyint` | `NULL` | si | Come ha detto si il cliente: 1 al banco, 2 telefono, 3 messaggio. |
| `schedeinterventoin` | `TelefonoNorm` | `varchar(20)` | `NULL` | si | Altro telefono con le sole cifre, per ritrovare il cliente. |
| `schedeinterventoin` | `NoteOggetto` | `varchar(500)` | `NULL` | si | Note sull oggetto: colore, memoria, segni. Le legge anche chi ripara, non si stampano. |
| `schedeinterventoin` | `Esterno` | `tinyint` | `0` | no | 0 in laboratorio, 1 dal cliente, 2 dal cliente e poi portato in laboratorio. |
| `schedeinterventoin` | `Indirizzo` | `varchar(255)` | `NULL` | si | Dove si va. |
| `schedeinterventoin` | `Referente` | `varchar(100)` | `NULL` | si | Chi si trova sul posto. |
| `schedeinterventoin` | `Appuntamento` | `datetime` | `NULL` | si | Giorno e ora. |
| `schedeinterventoin` | `Contratto` | `tinyint` | `0` | no | 1 = cliente con contratto: gli importi li decide il banco. |
| `schedeinterventoin` | `TariffaNome` | `varchar(60)` | `NULL` | si | La tariffa scelta; i valori qui sotto sono copiati e restano questi anche se il tariffario cambia. |
| `schedeinterventoin` | `PrezzoChiamata` | `decimal(10,2)` | `NULL` | si | Chiamata, IVA esclusa. |
| `schedeinterventoin` | `MinutiCompresi` | `int` | `NULL` | si | Minuti compresi nella chiamata. |
| `schedeinterventoin` | `PrezzoScatto` | `decimal(10,2)` | `NULL` | si | Ogni scatto di tempo, IVA esclusa. |
| `schedeinterventoin` | `MinutiScatto` | `int` | `NULL` | si | Quanti minuti dura uno scatto. |
| `schedeinterventoin` | `KmCompresi` | `int` | `NULL` | si | Chilometri che non si pagano. |
| `schedeinterventoin` | `PrezzoKm` | `decimal(10,2)` | `NULL` | si | Ogni chilometro oltre quelli compresi, IVA esclusa; vuoto = si decide volta per volta. |
| `schedeinterventoin` | `Impronta` | `char(64)` | `NULL` | si | Impronta dei dati del primo salvataggio: una ripetizione vale solo se sono identici. |

In `schedadocumenti` le righe nuove (`Tipo` maggiore di 0) hanno in `Importo` il **totale della riga, IVA compresa**, arrotondato al centesimo. `schedatipobenevoci.Gruppo` ha due valori in piu: 3 controllo del collaudo, 4 frase pronta.

In `schedeinterventoin`: `Difetto` e `InfoNote` (nota) passano da `varchar(100)` a `varchar(500)`; `StatoUsura` (danni) e `Accessori` (cose lasciate) da `varchar(100)` a `varchar(1000)`; `Richieste` (chiede anche) da `varchar(255)` a `varchar(1000)`; indice nuovo `idx_AziendaTelefonoNorm`.

Tabella nuova `schedatariffe`, il tariffario degli interventi dal cliente (una riga per tariffa e azienda, prezzi IVA esclusa): `id`, `AziendeId`, `Nome` `varchar(60)`, `PrezzoChiamata`, `MinutiCompresi`, `PrezzoScatto`, `MinutiScatto`, `KmCompresi`, `PrezzoKm` (vuoto = si decide volta per volta), `Attiva`, `Predefinita`. Lo script la crea vuota: la prima tariffa (50 euro con la prima ora, 25 ogni 30 minuti, 5 km compresi) la mette il gestionale.

## 3. Le routine

`AssistenzaSalva` riceve le note sull'oggetto e, se l'operatore li vuole tenere in elenco, la marca e il modello nuovi (`parNuovaMarca`, `parNuovoModello`): li aggiunge nello stesso salvataggio, senza doppioni, e la marca nasce **spenta**, quindi il sito non cambia. Riceve in `parEsterno` i dati dell'intervento dal cliente (luogo, appuntamento, tariffa copiata); l'accordo 5 e «a tariffa». Ha 37 parametri: dopo questo script il verify della fase 1, che ne aspetta 33, dice STOP ed è normale. Accetta anche riparazioni scritte al banco (`VarianteId` 0, `Nome`, `Tieni`): le crea nello stesso oggetto, spente se `Tieni` manca. Dopo il primo passo di lavoro rifiuta un importo o un accordo diverso (`IMPORTO_GIA_PATTUITO`). `Newschedeinterventoin` e `Modschedeinterventoin` cambiano solo per difetto e nota da 500 lettere, danni e cose lasciate da 1000, e `TelefonoNorm`.

`AssistenzaLavora` scrive un gesto alla volta: `IMPORTO` (nuova cifra pattuita, col motivo e il modo del consenso), `PREZZO` (il banco mette il prezzo a una riga del tecnico), `RIGA` (lavoro, ricambio, spesa), `ANNULLA` (toglie solo l'ultima riga nuova; quello che il cliente avrebbe letto diventa nota interna), `STATO` (in lavorazione, attesa ricambi, pronta, attesa cliente, rifiutata; con `parImporto` registra l'importo accettato dal cliente). Blocca la riparazione, controlla azienda e versione, rifiuta quelle consegnate, aggiunge il passo con operatore e ora e rende la versione nuova. Va chiamata fuori da una transazione.

## 20261227_ASSISTENZA_DB_3_preflight.sql

```sql
-- GESTIONALE-ASSISTENZA-3 (preflight, SOLA LETTURA). Esito atteso: ASSISTENZA_LAVORA_PREFLIGHT_OK. Con STOP fermarsi e mandare a Claude quello che si vede.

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
-- Se lo script della consegna e gia stato eseguito questo non va piu eseguito: toglierebbe i ricambi dal magazzino.
SET @ks_dopo = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaLavora' AND ROUTINE_DEFINITION LIKE '%AssistenzaRicambio%');
SET @ks_s = IF(@ks_dopo = 0, 'DO 0', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONSEGNA_GIA_ESEGUITA');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto' AND COLUMN_TYPE = 'varchar(500)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 22) * (SELECT IF(COUNT(*) = 37 AND SUM(PARAMETER_NAME IN ('parNoteOggetto', 'parNuovaMarca', 'parNuovoModello', 'parEsterno')) = 4, 1, 0) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaSalva') * (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_DEFINITION LIKE '%vImpronta%');
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ((PARAMETER_NAME IN ('parDifetto', 'parInfoNote') AND DTD_IDENTIFIER = 'varchar(500)') OR (PARAMETER_NAME IN ('parStatoUsura', 'parAccessori', 'parRichieste') AND DTD_IDENTIFIER = 'varchar(1000)')));
SET @ks_dl = COALESCE((SELECT IF(COUNT(*) = 5 AND SUM(CHARACTER_MAXIMUM_LENGTH IN (CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END, 500, CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END)) = 5, IF(SUM(CHARACTER_MAXIMUM_LENGTH = CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END) = 5, 500, 100), 0) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_dm = COALESCE((SELECT IF(SUM(CHARACTER_MAXIMUM_LENGTH <> CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END) > 0, 500, 100) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_ix = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'idx_AziendaTelefonoNorm');
SET @ks_tt = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe');
SET @ks_tg = IF(@ks_tt = 0 OR ((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND CONCAT_WS(' ', COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE) IN ('id int NO', 'AziendeId int NO', 'Nome varchar(60) NO', 'PrezzoChiamata decimal(10,2) NO', 'MinutiCompresi int NO', 'PrezzoScatto decimal(10,2) NO', 'MinutiScatto int NO', 'KmCompresi int NO', 'PrezzoKm decimal(10,2) YES', 'Attiva tinyint NO', 'Predefinita tinyint NO')) = 11 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND INDEX_NAME = 'uq_AziendaNome' AND NON_UNIQUE = 0) = 2), 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_dopo = 0 AND @ks_verok = 1 AND @ks_priv = 10 AND @ks_base = 24 AND @ks_prima = 3 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_tg = 1 AND @ks_c = @ks_g AND @ks_dl IN (100, 500), 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'ASSISTENZA_LAVORA_PREFLIGHT_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 10, 1, 0) AS PrivilegiOk, IF(@ks_base = 24 AND @ks_eng = 3, 1, 0) AS TabelleDiPartenzaOk, IF(@ks_prima = 3, 1, 0) AS PrimoScriptOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_dl AS LunghezzaTesti, @ks_ix AS IndiceTelefono, @ks_tt AS TabellaTariffe, @ks_rn AS RoutineLavora, @ks_rl AS RoutineAllargate;
```

## 20261227_ASSISTENZA_DB_3_forward.sql

```sql
-- GESTIONALE-ASSISTENZA-3 (forward): ventisei colonne nuove, il tariffario, difetto, danni, cose lasciate e nota passano da 100 a 500 lettere, un indice. Vale anche se era gia stata eseguita una versione precedente. Ripetibile. Esito atteso: ASSISTENZA_LAVORA_FORWARD_OK.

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
-- Se lo script della consegna e gia stato eseguito questo non va piu eseguito: toglierebbe i ricambi dal magazzino.
SET @ks_dopo = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaLavora' AND ROUTINE_DEFINITION LIKE '%AssistenzaRicambio%');
SET @ks_s = IF(@ks_dopo = 0, 'DO 0', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONSEGNA_GIA_ESEGUITA');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto' AND COLUMN_TYPE = 'varchar(500)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 22) * (SELECT IF(COUNT(*) = 37 AND SUM(PARAMETER_NAME IN ('parNoteOggetto', 'parNuovaMarca', 'parNuovoModello', 'parEsterno')) = 4, 1, 0) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaSalva') * (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_DEFINITION LIKE '%vImpronta%');
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ((PARAMETER_NAME IN ('parDifetto', 'parInfoNote') AND DTD_IDENTIFIER = 'varchar(500)') OR (PARAMETER_NAME IN ('parStatoUsura', 'parAccessori', 'parRichieste') AND DTD_IDENTIFIER = 'varchar(1000)')));
SET @ks_dl = COALESCE((SELECT IF(COUNT(*) = 5 AND SUM(CHARACTER_MAXIMUM_LENGTH IN (CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END, 500, CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END)) = 5, IF(SUM(CHARACTER_MAXIMUM_LENGTH = CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END) = 5, 500, 100), 0) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_dm = COALESCE((SELECT IF(SUM(CHARACTER_MAXIMUM_LENGTH <> CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END) > 0, 500, 100) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_ix = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'idx_AziendaTelefonoNorm');
SET @ks_tt = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe');
SET @ks_tg = IF(@ks_tt = 0 OR ((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND CONCAT_WS(' ', COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE) IN ('id int NO', 'AziendeId int NO', 'Nome varchar(60) NO', 'PrezzoChiamata decimal(10,2) NO', 'MinutiCompresi int NO', 'PrezzoScatto decimal(10,2) NO', 'MinutiScatto int NO', 'KmCompresi int NO', 'PrezzoKm decimal(10,2) YES', 'Attiva tinyint NO', 'Predefinita tinyint NO')) = 11 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND INDEX_NAME = 'uq_AziendaNome' AND NON_UNIQUE = 0) = 2), 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_dopo = 0 AND @ks_verok = 1 AND @ks_priv = 10 AND @ks_base = 24 AND @ks_prima = 3 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_tg = 1 AND @ks_c = @ks_g AND @ks_dl IN (100, 500), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 1, 1) = 0, 'ALTER TABLE schedadocumenti ADD COLUMN Tipo tinyint NOT NULL DEFAULT 0', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 2, 1) = 0, 'ALTER TABLE schedadocumenti ADD COLUMN CostoInterno decimal(10,2) NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 3, 1) = 0, 'ALTER TABLE schedadocumenti ADD COLUMN Minuti int NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 4, 1) = 0, 'ALTER TABLE schedadocumenti ADD COLUMN Data datetime NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 5, 1) = 0, 'ALTER TABLE schedadocumenti ADD COLUMN OperatoriId int NOT NULL DEFAULT 0', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 6, 1) = 0, 'ALTER TABLE schedelavorazione ADD COLUMN NotaInterna varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 7, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN Collaudo text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 8, 1) = 0, 'ALTER TABLE schedadocumenti ADD COLUMN DaPrezzare tinyint NOT NULL DEFAULT 0', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 9, 1) = 0, 'ALTER TABLE schedelavorazione ADD COLUMN RigaId int NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 10, 1) = 0, 'ALTER TABLE schedelavorazione ADD COLUMN ImportoPrima decimal(12,2) NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 11, 1) = 0, 'ALTER TABLE schedelavorazione ADD COLUMN ImportoDopo decimal(12,2) NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 12, 1) = 0, 'ALTER TABLE schedelavorazione ADD COLUMN ModoConsenso tinyint NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 13, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN TelefonoNorm varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 14, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN NoteOggetto varchar(500) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 15, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN Esterno tinyint NOT NULL DEFAULT 0', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 16, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN Indirizzo varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 17, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN Referente varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 18, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN Appuntamento datetime NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 19, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN Contratto tinyint NOT NULL DEFAULT 0', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 20, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN TariffaNome varchar(60) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 21, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN PrezzoChiamata decimal(10,2) NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 22, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN MinutiCompresi int NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 23, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN PrezzoScatto decimal(10,2) NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 24, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN MinutiScatto int NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 25, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN KmCompresi int NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 26, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN PrezzoKm decimal(10,2) NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 27, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN Impronta char(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_tt = 0, 'CREATE TABLE schedatariffe (id int NOT NULL AUTO_INCREMENT, AziendeId int NOT NULL, Nome varchar(60) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NOT NULL, PrezzoChiamata decimal(10,2) NOT NULL DEFAULT 0, MinutiCompresi int NOT NULL DEFAULT 0, PrezzoScatto decimal(10,2) NOT NULL DEFAULT 0, MinutiScatto int NOT NULL DEFAULT 30, KmCompresi int NOT NULL DEFAULT 0, PrezzoKm decimal(10,2) NULL DEFAULT NULL, Attiva tinyint NOT NULL DEFAULT 1, Predefinita tinyint NOT NULL DEFAULT 0, PRIMARY KEY (id), UNIQUE KEY uq_AziendaNome (AziendeId, Nome)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci', 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_dl = 100, 'ALTER TABLE schedeinterventoin MODIFY COLUMN Difetto varchar(500) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL, MODIFY COLUMN StatoUsura varchar(1000) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL, MODIFY COLUMN Accessori varchar(1000) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL, MODIFY COLUMN InfoNote varchar(500) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL, MODIFY COLUMN Richieste varchar(1000) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_ix = 0, 'ALTER TABLE schedeinterventoin ADD KEY idx_AziendaTelefonoNorm (AziendeId, TelefonoNorm)', 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'UPDATE schedeinterventoin SET TelefonoNorm = NULLIF(REGEXP_REPLACE(COALESCE(Telefono, ''''), ''[^0-9]'', ''''), '''') WHERE TelefonoNorm IS NULL AND COALESCE(Telefono, '''') <> ''''', 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto' AND COLUMN_TYPE = 'varchar(500)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 22) * (SELECT IF(COUNT(*) = 37 AND SUM(PARAMETER_NAME IN ('parNoteOggetto', 'parNuovaMarca', 'parNuovoModello', 'parEsterno')) = 4, 1, 0) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaSalva') * (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_DEFINITION LIKE '%vImpronta%');
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ((PARAMETER_NAME IN ('parDifetto', 'parInfoNote') AND DTD_IDENTIFIER = 'varchar(500)') OR (PARAMETER_NAME IN ('parStatoUsura', 'parAccessori', 'parRichieste') AND DTD_IDENTIFIER = 'varchar(1000)')));
SET @ks_dl = COALESCE((SELECT IF(COUNT(*) = 5 AND SUM(CHARACTER_MAXIMUM_LENGTH IN (CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END, 500, CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END)) = 5, IF(SUM(CHARACTER_MAXIMUM_LENGTH = CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END) = 5, 500, 100), 0) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_dm = COALESCE((SELECT IF(SUM(CHARACTER_MAXIMUM_LENGTH <> CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END) > 0, 500, 100) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_ix = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'idx_AziendaTelefonoNorm');
SET @ks_tt = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe');
SET @ks_tg = IF(@ks_tt = 0 OR ((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND CONCAT_WS(' ', COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE) IN ('id int NO', 'AziendeId int NO', 'Nome varchar(60) NO', 'PrezzoChiamata decimal(10,2) NO', 'MinutiCompresi int NO', 'PrezzoScatto decimal(10,2) NO', 'MinutiScatto int NO', 'KmCompresi int NO', 'PrezzoKm decimal(10,2) YES', 'Attiva tinyint NO', 'Predefinita tinyint NO')) = 11 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND INDEX_NAME = 'uq_AziendaNome' AND NON_UNIQUE = 0) = 2), 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 10 AND @ks_base = 24 AND @ks_prima = 3 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_tg = 1 AND @ks_c = @ks_g AND @ks_dl IN (100, 500), 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_tt = 1 AND @ks_g = '111111111111111111111111111' AND @ks_dl = 500 AND @ks_ix = 1, 'ASSISTENZA_LAVORA_FORWARD_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 10, 1, 0) AS PrivilegiOk, IF(@ks_base = 24 AND @ks_eng = 3, 1, 0) AS TabelleDiPartenzaOk, IF(@ks_prima = 3, 1, 0) AS PrimoScriptOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_dl AS LunghezzaTesti, @ks_ix AS IndiceTelefono, @ks_tt AS TabellaTariffe, @ks_rn AS RoutineLavora, @ks_rl AS RoutineAllargate;
```

## 20261227_ASSISTENZA_DB_3_routine.sql

```sql
-- GESTIONALE-ASSISTENZA-3 (routine): crea AssistenzaLavora e aggiorna AssistenzaSalva, Newschedeinterventoin e Modschedeinterventoin. Da eseguire DOPO il forward, con Halt on error attivo. Ripetibile. Esito atteso: ASSISTENZA_LAVORA_ROUTINE_OK.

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
-- Se lo script della consegna e gia stato eseguito questo non va piu eseguito: toglierebbe i ricambi dal magazzino.
SET @ks_dopo = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaLavora' AND ROUTINE_DEFINITION LIKE '%AssistenzaRicambio%');
SET @ks_s = IF(@ks_dopo = 0, 'DO 0', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONSEGNA_GIA_ESEGUITA');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto' AND COLUMN_TYPE = 'varchar(500)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 22) * (SELECT IF(COUNT(*) = 37 AND SUM(PARAMETER_NAME IN ('parNoteOggetto', 'parNuovaMarca', 'parNuovoModello', 'parEsterno')) = 4, 1, 0) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaSalva') * (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_DEFINITION LIKE '%vImpronta%');
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ((PARAMETER_NAME IN ('parDifetto', 'parInfoNote') AND DTD_IDENTIFIER = 'varchar(500)') OR (PARAMETER_NAME IN ('parStatoUsura', 'parAccessori', 'parRichieste') AND DTD_IDENTIFIER = 'varchar(1000)')));
SET @ks_dl = COALESCE((SELECT IF(COUNT(*) = 5 AND SUM(CHARACTER_MAXIMUM_LENGTH IN (CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END, 500, CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END)) = 5, IF(SUM(CHARACTER_MAXIMUM_LENGTH = CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END) = 5, 500, 100), 0) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_dm = COALESCE((SELECT IF(SUM(CHARACTER_MAXIMUM_LENGTH <> CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END) > 0, 500, 100) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_ix = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'idx_AziendaTelefonoNorm');
SET @ks_tt = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe');
SET @ks_tg = IF(@ks_tt = 0 OR ((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND CONCAT_WS(' ', COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE) IN ('id int NO', 'AziendeId int NO', 'Nome varchar(60) NO', 'PrezzoChiamata decimal(10,2) NO', 'MinutiCompresi int NO', 'PrezzoScatto decimal(10,2) NO', 'MinutiScatto int NO', 'KmCompresi int NO', 'PrezzoKm decimal(10,2) YES', 'Attiva tinyint NO', 'Predefinita tinyint NO')) = 11 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND INDEX_NAME = 'uq_AziendaNome' AND NON_UNIQUE = 0) = 2), 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_dopo = 0 AND @ks_verok = 1 AND @ks_priv = 10 AND @ks_base = 24 AND @ks_prima = 3 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_tg = 1 AND @ks_c = @ks_g AND @ks_dl IN (100, 500), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_tt = 1 AND @ks_g = '111111111111111111111111111' AND @ks_dl = 500 AND @ks_ix = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_tt = 1 AND @ks_g = '111111111111111111111111111' AND @ks_dl = 500 AND @ks_ix = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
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
DROP PROCEDURE IF EXISTS AssistenzaSalva;
DELIMITER $$
CREATE PROCEDURE AssistenzaSalva(IN parId int, IN parVersione int, IN parAziendeId int, IN parOperatoriId int, IN parUtentiId int, IN parNominativo varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCellulare varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parTelefono varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parEmail varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parTipoBeneId int, IN parMarca int, IN parModelliId int, IN parArticolo varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parSeriale1 varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parDifetto varchar(500) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parStatoUsura varchar(1000) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parAccessori varchar(1000) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parRichieste varchar(1000) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parInfoNote varchar(500) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNoteOggetto varchar(500) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parTipoAccordo int, IN parMaxSpesa decimal(12,2), IN parAcconto decimal(12,2), IN parDataPrevista date, IN parGaranzia int, IN parGiorniGaranzia int, IN parDaCompletare int, IN parConsensoOfferte int, IN parPezzi longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parRiparazioni longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parRichiesta char(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parSbloccoTipo int, IN parSblocco varchar(1000) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNuovaMarca varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNuovoModello varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parEsterno longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, OUT parRetVal int)
BEGIN
  DECLARE vId INT DEFAULT NULL;
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vAttesa INT DEFAULT 50;
  DECLARE vNumero INT DEFAULT 0;
  DECLARE vAnno INT DEFAULT 0;
  DECLARE vGiro INT DEFAULT 0;
  DECLARE vDoppio INT DEFAULT 0;
  DECLARE vRipetuta INT DEFAULT 0;
  DECLARE vVersione INT DEFAULT NULL;
  DECLARE vAzienda INT DEFAULT NULL;
  DECLARE vPrima CHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vImpronta CHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vIva DECIMAL(15,3) DEFAULT 0;
  DECLARE vE INT DEFAULT 0;
  DECLARE vN INT DEFAULT 0;
  DECLARE vPezzi JSON DEFAULT NULL;
  DECLARE vRip JSON DEFAULT NULL;
  DECLARE vSoglia INT DEFAULT 0;
  DECLARE vSpesa DECIMAL(15,2) DEFAULT 0;
  DECLARE vAccordo INT DEFAULT 0;
  DECLARE vNuovaMarca VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT '';
  DECLARE vNuovoModello VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT '';
  DECLARE vDati JSON DEFAULT NULL;
  DECLARE vEsterno INT DEFAULT 0;
  DECLARE vDove VARCHAR(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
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
  IF parAziendeId IS NULL OR NOT EXISTS (SELECT 1 FROM aziende a WHERE a.id = parAziendeId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_AZIENDA_NON_VALIDA';
  END IF;
  IF TRIM(COALESCE(parNominativo, '')) = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_IL_NOME';
  END IF;
  IF NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parCellulare USING latin1) USING utf8mb4), '')), '') IS NULL AND NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parTelefono USING latin1) USING utf8mb4), '')), '') IS NULL AND NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parEmail USING latin1) USING utf8mb4), '')), '') IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_UN_RECAPITO';
  END IF;
  IF parTipoBeneId IS NULL OR NOT EXISTS (SELECT 1 FROM schedatipobene b WHERE b.id = parTipoBeneId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_TIPO_NON_VALIDO';
  END IF;
  IF parTipoAccordo IS NULL OR parTipoAccordo NOT IN (1, 2, 3, 4, 5) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_ACCORDO_NON_VALIDO';
  END IF;
  IF COALESCE(parMaxSpesa, 0) < 0 OR COALESCE(parAcconto, 0) < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IMPORTO_NON_VALIDO';
  END IF;
  IF COALESCE(parId, 0) = 0 AND (parRichiesta IS NULL OR CHAR_LENGTH(parRichiesta) <> 36) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RICHIESTA_NON_VALIDA';
  END IF;
  IF parSbloccoTipo IS NOT NULL AND (parSbloccoTipo NOT IN (0, 1, 2) OR (parSbloccoTipo IN (1, 2) AND TRIM(COALESCE(parSblocco, '')) = '')) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_SBLOCCO_NON_VALIDO';
  END IF;
  IF COALESCE(JSON_VALID(COALESCE(NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parPezzi USING latin1) USING utf8mb4), '')), ''), '[]')), 0) = 0 OR COALESCE(JSON_VALID(COALESCE(NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parRiparazioni USING latin1) USING utf8mb4), '')), ''), '[]')), 0) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_ELENCHI_NON_VALIDI';
  END IF;
  SET vPezzi = CAST(COALESCE(NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parPezzi USING latin1) USING utf8mb4), '')), ''), '[]') AS JSON);
  SET vRip = CAST(COALESCE(NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parRiparazioni USING latin1) USING utf8mb4), '')), ''), '[]') AS JSON);
  IF JSON_TYPE(vPezzi) <> 'ARRAY' OR JSON_TYPE(vRip) <> 'ARRAY' OR JSON_LENGTH(vPezzi) > 20 OR JSON_LENGTH(vRip) > 30 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_ELENCHI_NON_VALIDI';
  END IF;
  IF COALESCE(JSON_VALID(COALESCE(NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parEsterno USING latin1) USING utf8mb4), '')), ''), '{}')), 0) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_ELENCHI_NON_VALIDI';
  END IF;
  SET vDati = CAST(COALESCE(NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parEsterno USING latin1) USING utf8mb4), '')), ''), '{}') AS JSON);
  SELECT IF(e.Esterno = 1, 1, 0), NULLIF(TRIM(COALESCE(e.Indirizzo, '')), ''), IF(e.Esterno = 1 AND parTipoAccordo = 5 AND (e.PrezzoChiamata IS NULL OR e.PrezzoChiamata < 0 OR e.MinutiCompresi IS NULL OR e.MinutiCompresi < 0 OR e.PrezzoScatto IS NULL OR e.PrezzoScatto < 0 OR e.MinutiScatto IS NULL OR e.MinutiScatto <= 0 OR e.KmCompresi IS NULL OR e.KmCompresi < 0 OR COALESCE(e.PrezzoKm, 0) < 0), 1, 0) INTO vEsterno, vDove, vE FROM JSON_TABLE(vDati, '$' COLUMNS (Esterno INT PATH '$.Esterno' NULL ON EMPTY NULL ON ERROR, Indirizzo VARCHAR(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Indirizzo' NULL ON EMPTY NULL ON ERROR, Referente VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Referente' NULL ON EMPTY NULL ON ERROR, Appuntamento DATETIME PATH '$.Appuntamento' NULL ON EMPTY NULL ON ERROR, Contratto INT PATH '$.Contratto' NULL ON EMPTY NULL ON ERROR, TariffaNome VARCHAR(60) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.TariffaNome' NULL ON EMPTY NULL ON ERROR, PrezzoChiamata DECIMAL(10,2) PATH '$.PrezzoChiamata' NULL ON EMPTY NULL ON ERROR, MinutiCompresi INT PATH '$.MinutiCompresi' NULL ON EMPTY NULL ON ERROR, PrezzoScatto DECIMAL(10,2) PATH '$.PrezzoScatto' NULL ON EMPTY NULL ON ERROR, MinutiScatto INT PATH '$.MinutiScatto' NULL ON EMPTY NULL ON ERROR, KmCompresi INT PATH '$.KmCompresi' NULL ON EMPTY NULL ON ERROR, PrezzoKm DECIMAL(10,2) PATH '$.PrezzoKm' NULL ON EMPTY NULL ON ERROR)) e;
  SET vEsterno = COALESCE(vEsterno, 0);
  IF vEsterno = 1 AND vDove IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_IL_LUOGO';
  END IF;
  IF vE > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_TARIFFA_NON_VALIDA';
  END IF;
  SELECT COALESCE(SUM(IF(TRIM(COALESCE(j.Descrizione, '')) = '', 1, 0)), 0) INTO vE FROM JSON_TABLE(vPezzi, '$[*]' COLUMNS (Riga FOR ORDINALITY, Descrizione VARCHAR(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Descrizione' NULL ON EMPTY NULL ON ERROR)) j;
  IF vE > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_PEZZO_SENZA_NOME';
  END IF;
  SELECT COUNT(*), COUNT(DISTINCT IF(COALESCE(j.VarianteId, 0) > 0, CONCAT('#', j.VarianteId), LEFT(TRIM(j.Nome), 50))), COALESCE(SUM(IF((COALESCE(j.VarianteId, 0) > 0 AND v.id IS NULL) OR (COALESCE(j.VarianteId, 0) <= 0 AND TRIM(COALESCE(j.Nome, '')) = '') OR COALESCE(j.Prezzo, 0) < 0, 1, 0)), 0) INTO vN, vGiro, vE FROM JSON_TABLE(vRip, '$[*]' COLUMNS (Riga FOR ORDINALITY, VarianteId INT PATH '$.VarianteId' NULL ON EMPTY NULL ON ERROR, Prezzo DECIMAL(12,2) PATH '$.Prezzo' NULL ON EMPTY NULL ON ERROR, Nome VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Nome' NULL ON EMPTY NULL ON ERROR, Tieni INT PATH '$.Tieni' NULL ON EMPTY NULL ON ERROR)) j LEFT JOIN schedatipobenevariante v ON v.id = j.VarianteId AND v.schedatipobeneid = parTipoBeneId;
  IF vE > 0 OR vN <> vGiro THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RIPARAZIONE_NON_VALIDA';
  END IF;
  IF vN = 0 AND NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parDifetto USING latin1) USING utf8mb4), '')), '') IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_IL_DIFETTO';
  END IF;
  SET vGiro = 0;
  SET SESSION innodb_lock_wait_timeout = 5;
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET vTrn = 1;
  SELECT COALESCE(MAX(i.Valore), 0) INTO vIva FROM iva i WHERE i.id IN (SELECT d.IvaVId FROM ivadefault d WHERE CURDATE() BETWEEN d.Dal AND d.Al);
  IF vN > 0 AND vIva <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IVA_NON_TROVATA';
  END IF;
  IF COALESCE(parId, 0) = 0 THEN
    SET vAnno = YEAR(CURDATE());
    SET vImpronta = SHA2(CAST(JSON_ARRAY(parAziendeId, parUtentiId, parNominativo, parCellulare, parTelefono, parEmail, parTipoBeneId, parMarca, parModelliId, parArticolo, parSeriale1, parDifetto, parStatoUsura, parAccessori, parRichieste, parInfoNote, parNoteOggetto, parTipoAccordo, parMaxSpesa, parAcconto, parDataPrevista, parGaranzia, parGiorniGaranzia, parDaCompletare, parConsensoOfferte, parPezzi, parRiparazioni, parSbloccoTipo, parSblocco, parNuovaMarca, parNuovoModello, parEsterno) AS CHAR CHARACTER SET utf8mb4), 256);
    giri: LOOP
      SELECT MAX(s.id), MAX(s.AziendeId), MAX(s.Impronta) INTO vId, vAzienda, vPrima FROM schedeinterventoin s WHERE s.Richiesta = parRichiesta;
      IF vId IS NOT NULL THEN
        SET vRipetuta = 1;
        LEAVE giri;
      END IF;
      IF vGiro >= 5 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_OCCUPATA_RIPROVARE';
      END IF;
      SET vGiro = vGiro + 1;
      SELECT COALESCE(MAX(s.NumIntervento), 0) + 1 INTO vNumero FROM schedeinterventoin s WHERE s.AziendeId = parAziendeId AND s.AnnoIntervento = vAnno;
      SELECT COALESCE(MAX(IF(i.Valore REGEXP '^[0-9]{1,9}$', CAST(i.Valore AS UNSIGNED), 0)), 0) INTO vSoglia FROM schedaimpostazioni i WHERE i.AziendeId = parAziendeId AND i.NomeComputer = '' AND i.Chiave = CONCAT('ProssimoNumero', vAnno);
      IF vSoglia > vNumero THEN
        SET vNumero = vSoglia;
      END IF;
      SET vDoppio = 0;
      BEGIN
        DECLARE CONTINUE HANDLER FOR 1062 SET vDoppio = 1;
        INSERT INTO schedeinterventoin (AziendeId, NumUnivoco, NumIntervento, AnnoIntervento, DataIngresso, OperatoriId, Privacy, Richiesta, Versione, SbloccoTipo, SbloccoCifrato, DataPrevista, UtentiId, Nominativo, Telefono, Cellulare, CellulareNorm, TelefonoNorm, Email, Garanzia, TipoBeneId, Marca, ModelliId, Articolo, Seriale1, Accessori, StatoUsura, Difetto, Richieste, InfoNote, NoteOggetto, MaxSpesa, Acconto, TipoAccordo, GiorniGaranzia, DaCompletare, ConsensoOfferte, Impronta)
        VALUES (parAziendeId, LEFT(SHA2(CONCAT(UUID(), RAND(), parRichiesta), 256), 8), vNumero, vAnno, CURDATE(), COALESCE(parOperatoriId, 0), 1, parRichiesta, 0, IF(parSbloccoTipo IN (1, 2), parSbloccoTipo, 0), IF(parSbloccoTipo IN (1, 2), TRIM(parSblocco), NULL), parDataPrevista, NULLIF(parUtentiId, 0), TRIM(CONVERT(CONVERT(parNominativo USING latin1) USING utf8mb4)), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parTelefono USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parCellulare USING latin1) USING utf8mb4), '')), ''), NULLIF(REGEXP_REPLACE(COALESCE(parCellulare, ''), '[^0-9]', ''), ''), NULLIF(REGEXP_REPLACE(COALESCE(parTelefono, ''), '[^0-9]', ''), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parEmail USING latin1) USING utf8mb4), '')), ''), COALESCE(parGaranzia, 0), parTipoBeneId, NULLIF(parMarca, 0), NULLIF(parModelliId, 0), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parArticolo USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parSeriale1 USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parAccessori USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parStatoUsura USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parDifetto USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parRichieste USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parInfoNote USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parNoteOggetto USING latin1) USING utf8mb4), '')), ''), COALESCE(parMaxSpesa, 0), COALESCE(parAcconto, 0), parTipoAccordo, parGiorniGaranzia, IF(COALESCE(parDaCompletare, 0) = 0, 0, 1), parConsensoOfferte, vImpronta);
      END;
      IF vDoppio = 0 THEN
        SET vId = LAST_INSERT_ID();
        LEAVE giri;
      END IF;
    END LOOP;
    IF vRipetuta = 1 THEN
      IF vAzienda <> parAziendeId OR NOT (vPrima <=> vImpronta) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RICHIESTA_GIA_USATA';
      END IF;
    ELSE
      INSERT INTO schedelavorazione (SchedaId, StatoInterventoId, Data, OperatoriId, InSede, Costo) VALUES (vId, -1, NOW(), COALESCE(parOperatoriId, 0), 1, 0);
    END IF;
  ELSE
    BEGIN
      DECLARE EXIT HANDLER FOR 3572 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_OCCUPATA_RIPROVARE';
      SELECT MAX(s.AziendeId), MAX(s.Versione), MAX(s.MaxSpesa), MAX(s.TipoAccordo), COUNT(*) INTO vAzienda, vVersione, vSpesa, vAccordo, vE FROM schedeinterventoin s WHERE s.id = parId FOR UPDATE NOWAIT;
    END;
    IF vE = 0 OR NOT (vAzienda <=> parAziendeId) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_INESISTENTE';
    END IF;
    IF NOT (vVersione <=> parVersione) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_SCHEDA_CAMBIATA';
    END IF;
    IF EXISTS (SELECT 1 FROM schedelavorazione l WHERE l.SchedaId = parId AND l.StatoInterventoId = -2) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_GIA_CONSEGNATA';
    END IF;
    IF EXISTS (SELECT 1 FROM schedeinterventopezzi p WHERE p.SchedaId = parId AND p.Reso <> 0) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_PEZZI_GIA_RESI';
    END IF;
    IF COALESCE(vAccordo, 0) > 0 AND (vAccordo <> parTipoAccordo OR COALESCE(vSpesa, 0) <> COALESCE(parMaxSpesa, 0)) AND EXISTS (SELECT 1 FROM schedelavorazione l WHERE l.SchedaId = parId AND l.StatoInterventoId <> -1) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IMPORTO_GIA_PATTUITO';
    END IF;
    UPDATE schedeinterventoin SET DataPrevista = parDataPrevista, UtentiId = NULLIF(parUtentiId, 0), Nominativo = TRIM(CONVERT(CONVERT(parNominativo USING latin1) USING utf8mb4)), Telefono = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parTelefono USING latin1) USING utf8mb4), '')), ''), Cellulare = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parCellulare USING latin1) USING utf8mb4), '')), ''), CellulareNorm = NULLIF(REGEXP_REPLACE(COALESCE(parCellulare, ''), '[^0-9]', ''), ''), TelefonoNorm = NULLIF(REGEXP_REPLACE(COALESCE(parTelefono, ''), '[^0-9]', ''), ''), Email = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parEmail USING latin1) USING utf8mb4), '')), ''), Garanzia = COALESCE(parGaranzia, 0), TipoBeneId = parTipoBeneId, Marca = NULLIF(parMarca, 0), ModelliId = NULLIF(parModelliId, 0), Articolo = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parArticolo USING latin1) USING utf8mb4), '')), ''), Seriale1 = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parSeriale1 USING latin1) USING utf8mb4), '')), ''), Accessori = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parAccessori USING latin1) USING utf8mb4), '')), ''), StatoUsura = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parStatoUsura USING latin1) USING utf8mb4), '')), ''), Difetto = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parDifetto USING latin1) USING utf8mb4), '')), ''), Richieste = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parRichieste USING latin1) USING utf8mb4), '')), ''), InfoNote = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parInfoNote USING latin1) USING utf8mb4), '')), ''), NoteOggetto = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parNoteOggetto USING latin1) USING utf8mb4), '')), ''), MaxSpesa = COALESCE(parMaxSpesa, 0), Acconto = COALESCE(parAcconto, 0), TipoAccordo = parTipoAccordo, GiorniGaranzia = parGiorniGaranzia, DaCompletare = IF(COALESCE(parDaCompletare, 0) = 0, 0, 1), ConsensoOfferte = parConsensoOfferte, SbloccoTipo = IF(parSbloccoTipo IS NULL, SbloccoTipo, IF(parSbloccoTipo IN (1, 2), parSbloccoTipo, 0)), SbloccoCifrato = IF(parSbloccoTipo IS NULL, SbloccoCifrato, IF(parSbloccoTipo IN (1, 2), TRIM(parSblocco), NULL)), Versione = Versione + 1 WHERE id = parId;
    DELETE FROM schedeinterventopezzi WHERE SchedaId = parId;
    DELETE FROM schedainterventoin_varianti WHERE schedeinterventoinid = parId;
    SET vId = parId;
  END IF;
  IF vRipetuta = 0 THEN
    -- Una scheda gia portata in laboratorio (2) tiene i dati dell'intervento
    SELECT s.Esterno INTO vE FROM schedeinterventoin s WHERE s.id = vId;
    IF vE <> 2 THEN
      IF parTipoAccordo = 5 AND vEsterno = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_ACCORDO_NON_VALIDO';
      END IF;
      UPDATE schedeinterventoin s JOIN JSON_TABLE(vDati, '$' COLUMNS (Esterno INT PATH '$.Esterno' NULL ON EMPTY NULL ON ERROR, Indirizzo VARCHAR(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Indirizzo' NULL ON EMPTY NULL ON ERROR, Referente VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Referente' NULL ON EMPTY NULL ON ERROR, Appuntamento DATETIME PATH '$.Appuntamento' NULL ON EMPTY NULL ON ERROR, Contratto INT PATH '$.Contratto' NULL ON EMPTY NULL ON ERROR, TariffaNome VARCHAR(60) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.TariffaNome' NULL ON EMPTY NULL ON ERROR, PrezzoChiamata DECIMAL(10,2) PATH '$.PrezzoChiamata' NULL ON EMPTY NULL ON ERROR, MinutiCompresi INT PATH '$.MinutiCompresi' NULL ON EMPTY NULL ON ERROR, PrezzoScatto DECIMAL(10,2) PATH '$.PrezzoScatto' NULL ON EMPTY NULL ON ERROR, MinutiScatto INT PATH '$.MinutiScatto' NULL ON EMPTY NULL ON ERROR, KmCompresi INT PATH '$.KmCompresi' NULL ON EMPTY NULL ON ERROR, PrezzoKm DECIMAL(10,2) PATH '$.PrezzoKm' NULL ON EMPTY NULL ON ERROR)) e ON s.id = vId SET s.Esterno = vEsterno, s.Contratto = IF(vEsterno = 1 AND COALESCE(e.Contratto, 0) <> 0, 1, 0), s.Indirizzo = IF(vEsterno = 1, NULLIF(TRIM(COALESCE(e.Indirizzo, '')), ''), NULL), s.Referente = IF(vEsterno = 1, NULLIF(TRIM(COALESCE(e.Referente, '')), ''), NULL), s.Appuntamento = IF(vEsterno = 1, e.Appuntamento, NULL), s.TariffaNome = IF(vEsterno = 1, NULLIF(TRIM(COALESCE(e.TariffaNome, '')), ''), NULL), s.PrezzoChiamata = IF(vEsterno = 1, e.PrezzoChiamata, NULL), s.MinutiCompresi = IF(vEsterno = 1, e.MinutiCompresi, NULL), s.PrezzoScatto = IF(vEsterno = 1, e.PrezzoScatto, NULL), s.MinutiScatto = IF(vEsterno = 1, e.MinutiScatto, NULL), s.KmCompresi = IF(vEsterno = 1, e.KmCompresi, NULL), s.PrezzoKm = IF(vEsterno = 1, e.PrezzoKm, NULL);
    END IF;
  END IF;
  SET vNuovaMarca = TRIM(COALESCE(CONVERT(CONVERT(parNuovaMarca USING latin1) USING utf8mb4), ''));
  SET vNuovoModello = TRIM(COALESCE(CONVERT(CONVERT(parNuovoModello USING latin1) USING utf8mb4), ''));
  IF vRipetuta = 0 AND ((vNuovaMarca <> '' AND COALESCE(parMarca, 0) = 0) OR (vNuovoModello <> '' AND COALESCE(parModelliId, 0) = 0)) THEN
    -- Una postazione alla volta: la tabella delle marche non ha un indice unico sul nome
    SELECT t.id INTO vE FROM schedatipobene t ORDER BY t.id LIMIT 1 FOR UPDATE;
    IF vNuovaMarca <> '' AND COALESCE(parMarca, 0) = 0 THEN
      SET parMarca = (SELECT m.id FROM marche m WHERE TRIM(CONVERT(m.Descrizione USING utf8mb4)) COLLATE utf8mb4_0900_ai_ci = vNuovaMarca ORDER BY COALESCE(m.Abilitato, 1) DESC, m.id LIMIT 1);
      IF parMarca IS NULL THEN
        INSERT INTO marche (Descrizione, Abilitato, Ordinamento) VALUES (vNuovaMarca, 0, 0);
        SET parMarca = LAST_INSERT_ID();
      END IF;
    END IF;
    IF vNuovoModello <> '' AND COALESCE(parModelliId, 0) = 0 THEN
      INSERT INTO schedamodelli (TipoBeneId, MarcheId, Descrizione, Ordinamento, Abilitato)
      SELECT parTipoBeneId, COALESCE(parMarca, 0), vNuovoModello, COALESCE(MAX(x.Ordinamento), 0) + 1, 1 FROM schedamodelli x WHERE x.TipoBeneId = parTipoBeneId
      ON DUPLICATE KEY UPDATE Abilitato = 1;
      SET parModelliId = (SELECT d.id FROM schedamodelli d WHERE d.TipoBeneId = parTipoBeneId AND d.MarcheId = COALESCE(parMarca, 0) AND d.Descrizione = vNuovoModello);
    END IF;
    UPDATE schedeinterventoin SET Marca = NULLIF(parMarca, 0), ModelliId = NULLIF(parModelliId, 0) WHERE id = vId;
  END IF;
  IF vRipetuta = 0 THEN
    INSERT INTO schedeinterventopezzi (SchedaId, Progressivo, Descrizione)
    SELECT vId, j.Riga, LEFT(TRIM(j.Descrizione), 100) FROM JSON_TABLE(vPezzi, '$[*]' COLUMNS (Riga FOR ORDINALITY, Descrizione VARCHAR(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Descrizione' NULL ON EMPTY NULL ON ERROR)) j ORDER BY j.Riga;
    INSERT INTO schedatipobenevariante (schedatipobeneid, Variante, Prezzo, Attivo)
    SELECT parTipoBeneId, LEFT(TRIM(j.Nome), 50), 0, IF(COALESCE(j.Tieni, 0) = 0, 0, 1) FROM JSON_TABLE(vRip, '$[*]' COLUMNS (Riga FOR ORDINALITY, VarianteId INT PATH '$.VarianteId' NULL ON EMPTY NULL ON ERROR, Prezzo DECIMAL(12,2) PATH '$.Prezzo' NULL ON EMPTY NULL ON ERROR, Nome VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Nome' NULL ON EMPTY NULL ON ERROR, Tieni INT PATH '$.Tieni' NULL ON EMPTY NULL ON ERROR)) j WHERE COALESCE(j.VarianteId, 0) <= 0 AND NOT EXISTS (SELECT 1 FROM schedatipobenevariante w WHERE w.schedatipobeneid = parTipoBeneId AND TRIM(w.Variante) = LEFT(TRIM(j.Nome), 50)) ORDER BY j.Riga;
    UPDATE schedatipobenevariante v JOIN JSON_TABLE(vRip, '$[*]' COLUMNS (Riga FOR ORDINALITY, VarianteId INT PATH '$.VarianteId' NULL ON EMPTY NULL ON ERROR, Prezzo DECIMAL(12,2) PATH '$.Prezzo' NULL ON EMPTY NULL ON ERROR, Nome VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Nome' NULL ON EMPTY NULL ON ERROR, Tieni INT PATH '$.Tieni' NULL ON EMPTY NULL ON ERROR)) j ON COALESCE(j.VarianteId, 0) <= 0 AND COALESCE(j.Tieni, 0) <> 0 AND TRIM(v.Variante) = LEFT(TRIM(j.Nome), 50) SET v.Attivo = 1 WHERE v.schedatipobeneid = parTipoBeneId;
    INSERT IGNORE INTO schedalistino (VarianteId, ModelliId, Prezzo)
    SELECT MIN(v.id), COALESCE(parModelliId, 0), MAX(j.Prezzo) FROM JSON_TABLE(vRip, '$[*]' COLUMNS (Riga FOR ORDINALITY, VarianteId INT PATH '$.VarianteId' NULL ON EMPTY NULL ON ERROR, Prezzo DECIMAL(12,2) PATH '$.Prezzo' NULL ON EMPTY NULL ON ERROR, Nome VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Nome' NULL ON EMPTY NULL ON ERROR, Tieni INT PATH '$.Tieni' NULL ON EMPTY NULL ON ERROR)) j JOIN schedatipobenevariante v ON v.schedatipobeneid = parTipoBeneId AND TRIM(v.Variante) = LEFT(TRIM(j.Nome), 50) WHERE COALESCE(j.VarianteId, 0) <= 0 AND COALESCE(j.Tieni, 0) <> 0 AND j.Prezzo IS NOT NULL GROUP BY j.Riga;
    INSERT INTO schedainterventoin_varianti (schedeinterventoinid, Schedatipobenevarianteid, Variante, PrezzoManuale, PrezzoManualeIvato, ivavalore)
    SELECT vId, v.id, v.Variante, IF(j.Prezzo IS NULL, NULL, ROUND(j.Prezzo / (1 + vIva / 100), 3)), j.Prezzo, vIva FROM JSON_TABLE(vRip, '$[*]' COLUMNS (Riga FOR ORDINALITY, VarianteId INT PATH '$.VarianteId' NULL ON EMPTY NULL ON ERROR, Prezzo DECIMAL(12,2) PATH '$.Prezzo' NULL ON EMPTY NULL ON ERROR, Nome VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Nome' NULL ON EMPTY NULL ON ERROR, Tieni INT PATH '$.Tieni' NULL ON EMPTY NULL ON ERROR)) j JOIN schedatipobenevariante v ON v.id = IF(COALESCE(j.VarianteId, 0) > 0, j.VarianteId, (SELECT MIN(w.id) FROM schedatipobenevariante w WHERE w.schedatipobeneid = parTipoBeneId AND TRIM(w.Variante) = LEFT(TRIM(j.Nome), 50))) ORDER BY j.Riga;
  END IF;
  COMMIT;
  SET vTrn = 0;
  SET SESSION innodb_lock_wait_timeout = vAttesa;
  SET parRetVal = vId;
END$$
DELIMITER ;
SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS Newschedeinterventoin;
DELIMITER $$
CREATE PROCEDURE Newschedeinterventoin(IN parAziendeId int, IN parNumUnivoco varchar(8), IN parNumIntervento int, IN parDataIngresso date, IN parDataPrevista date, IN parUtentiId int, IN parOperatoriId int, IN parNominativo varchar(150), IN parPiva varchar(16), IN parTelefono varchar(20), IN parCellulare varchar(20), IN parGaranzia int, IN parDocAcquisto varchar(15), IN parNumero varchar(50), IN parDataDoc date, IN parSms int, IN parNumSms varchar(20), IN parbackupdati int, IN parelencobackup varchar(255), IN parTipoBeneId int, IN parMarca int, IN parArticolo varchar(100), IN parSeriale1 varchar(50), IN parSeriale2 varchar(50), IN parInfoVarianti varchar(50), IN parAccessori varchar(1000), IN parStatoUsura varchar(1000), IN parDifetto varchar(500), IN parPassword varchar(100), IN parFirma mediumblob, IN parCostoMinimo double(15,3), IN parMaxSpesa double(15,3), IN parAcconto double(15,3), IN parAvviso int, IN parPrivacy int, IN parInfoNote varchar(500), OUT parRetVal int)
BEGIN
  INSERT INTO schedeinterventoin SET
    `AziendeId` = parAziendeId,
    `NumUnivoco` = parNumUnivoco,
    `NumIntervento` = parNumIntervento,
    `DataIngresso` = parDataIngresso,
    `DataPrevista` = parDataPrevista,
    `UtentiId` = parUtentiId,
    `OperatoriId` = parOperatoriId,
    `Nominativo` = parNominativo,
    `Piva` = parPiva,
    `Telefono` = parTelefono,
    `Cellulare` = parCellulare,
    `Garanzia` = parGaranzia,
    `DocAcquisto` = parDocAcquisto,
    `Numero` = parNumero,
    `DataDoc` = parDataDoc,
    `Sms` = parSms,
    `NumSms` = parNumSms,
    `backupdati` = parbackupdati,
    `elencobackup` = parelencobackup,
    `TipoBeneId` = parTipoBeneId,
    `Marca` = parMarca,
    `Articolo` = parArticolo,
    `Seriale1` = parSeriale1,
    `Seriale2` = parSeriale2,
    `InfoVarianti` = parInfoVarianti,
    `Accessori` = parAccessori,
    `StatoUsura` = parStatoUsura,
    `Difetto` = parDifetto,
    `Password` = parPassword,
    `Firma` = parFirma,
    `CostoMinimo` = parCostoMinimo,
    `MaxSpesa` = parMaxSpesa,
    `Acconto` = parAcconto,
    `Avviso` = parAvviso,
    `Privacy` = parPrivacy,
    `InfoNote` = parInfoNote,
    `AnnoIntervento` = YEAR(parDataIngresso),
    `TelefonoNorm` = NULLIF(REGEXP_REPLACE(COALESCE(parTelefono, ''), '[^0-9]', ''), ''),
    `CellulareNorm` = NULLIF(REGEXP_REPLACE(COALESCE(parCellulare, ''), '[^0-9]', ''), '')
;
  SET parRetVal = LAST_INSERT_ID();
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS Modschedeinterventoin;
DELIMITER $$
CREATE PROCEDURE Modschedeinterventoin(IN parAziendeId int, IN parNumUnivoco varchar(8), IN parNumIntervento int, IN parDataIngresso date, IN parDataPrevista date, IN parUtentiId int, IN parOperatoriId int, IN parNominativo varchar(150), IN parPiva varchar(16), IN parTelefono varchar(20), IN parCellulare varchar(20), IN parGaranzia int, IN parDocAcquisto varchar(15), IN parNumero varchar(50), IN parDataDoc date, IN parSms int, IN parNumSms varchar(20), IN parbackupdati int, IN parelencobackup varchar(255), IN parTipoBeneId int, IN parMarca int, IN parArticolo varchar(100), IN parSeriale1 varchar(50), IN parSeriale2 varchar(50), IN parInfoVarianti varchar(50), IN parAccessori varchar(1000), IN parStatoUsura varchar(1000), IN parDifetto varchar(500), IN parPassword varchar(100), IN parFirma mediumblob, IN parCostoMinimo double(15,3), IN parMaxSpesa double(15,3), IN parAcconto double(15,3), IN parAvviso int, IN parPrivacy int, IN parInfoNote varchar(500), IN parID int, OUT parRetVal int)
BEGIN
  UPDATE schedeinterventoin SET
    `AziendeId` = parAziendeId,
    `NumUnivoco` = parNumUnivoco,
    `NumIntervento` = parNumIntervento,
    `DataIngresso` = parDataIngresso,
    `DataPrevista` = parDataPrevista,
    `UtentiId` = parUtentiId,
    `OperatoriId` = parOperatoriId,
    `Nominativo` = parNominativo,
    `Piva` = parPiva,
    `Telefono` = parTelefono,
    `Cellulare` = parCellulare,
    `Garanzia` = parGaranzia,
    `DocAcquisto` = parDocAcquisto,
    `Numero` = parNumero,
    `DataDoc` = parDataDoc,
    `Sms` = parSms,
    `NumSms` = parNumSms,
    `backupdati` = parbackupdati,
    `elencobackup` = parelencobackup,
    `TipoBeneId` = parTipoBeneId,
    `Marca` = parMarca,
    `Articolo` = parArticolo,
    `Seriale1` = parSeriale1,
    `Seriale2` = parSeriale2,
    `InfoVarianti` = parInfoVarianti,
    `Accessori` = parAccessori,
    `StatoUsura` = parStatoUsura,
    `Difetto` = parDifetto,
    `Password` = parPassword,
    `Firma` = parFirma,
    `CostoMinimo` = parCostoMinimo,
    `MaxSpesa` = parMaxSpesa,
    `Acconto` = parAcconto,
    `Avviso` = parAvviso,
    `Privacy` = parPrivacy,
    `InfoNote` = parInfoNote,
    `TelefonoNorm` = NULLIF(REGEXP_REPLACE(COALESCE(parTelefono, ''), '[^0-9]', ''), ''),
    `CellulareNorm` = NULLIF(REGEXP_REPLACE(COALESCE(parCellulare, ''), '[^0-9]', ''), ''),
    `Versione` = `Versione` + 1
 WHERE ID = parID;
  SET parRetVal = parID;
END$$
DELIMITER ;
SET SESSION sql_mode = @ks_sql_mode_prima;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto' AND COLUMN_TYPE = 'varchar(500)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 22) * (SELECT IF(COUNT(*) = 37 AND SUM(PARAMETER_NAME IN ('parNoteOggetto', 'parNuovaMarca', 'parNuovoModello', 'parEsterno')) = 4, 1, 0) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaSalva') * (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_DEFINITION LIKE '%vImpronta%');
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ((PARAMETER_NAME IN ('parDifetto', 'parInfoNote') AND DTD_IDENTIFIER = 'varchar(500)') OR (PARAMETER_NAME IN ('parStatoUsura', 'parAccessori', 'parRichieste') AND DTD_IDENTIFIER = 'varchar(1000)')));
SET @ks_dl = COALESCE((SELECT IF(COUNT(*) = 5 AND SUM(CHARACTER_MAXIMUM_LENGTH IN (CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END, 500, CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END)) = 5, IF(SUM(CHARACTER_MAXIMUM_LENGTH = CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END) = 5, 500, 100), 0) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_dm = COALESCE((SELECT IF(SUM(CHARACTER_MAXIMUM_LENGTH <> CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END) > 0, 500, 100) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_ix = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'idx_AziendaTelefonoNorm');
SET @ks_tt = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe');
SET @ks_tg = IF(@ks_tt = 0 OR ((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND CONCAT_WS(' ', COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE) IN ('id int NO', 'AziendeId int NO', 'Nome varchar(60) NO', 'PrezzoChiamata decimal(10,2) NO', 'MinutiCompresi int NO', 'PrezzoScatto decimal(10,2) NO', 'MinutiScatto int NO', 'KmCompresi int NO', 'PrezzoKm decimal(10,2) YES', 'Attiva tinyint NO', 'Predefinita tinyint NO')) = 11 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND INDEX_NAME = 'uq_AziendaNome' AND NON_UNIQUE = 0) = 2), 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 10 AND @ks_base = 24 AND @ks_prima = 3 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_tg = 1 AND @ks_c = @ks_g AND @ks_dl IN (100, 500), 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_rn = 1 AND @ks_rl = 13, 'ASSISTENZA_LAVORA_ROUTINE_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 10, 1, 0) AS PrivilegiOk, IF(@ks_base = 24 AND @ks_eng = 3, 1, 0) AS TabelleDiPartenzaOk, IF(@ks_prima = 3, 1, 0) AS PrimoScriptOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_dl AS LunghezzaTesti, @ks_ix AS IndiceTelefono, @ks_tt AS TabellaTariffe, @ks_rn AS RoutineLavora, @ks_rl AS RoutineAllargate;
```

## 20261227_ASSISTENZA_DB_3_verify.sql

```sql
-- GESTIONALE-ASSISTENZA-3 (verify, SOLA LETTURA). Esito atteso: ASSISTENZA_LAVORA_VERIFY_OK.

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
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto' AND COLUMN_TYPE = 'varchar(500)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 22) * (SELECT IF(COUNT(*) = 37 AND SUM(PARAMETER_NAME IN ('parNoteOggetto', 'parNuovaMarca', 'parNuovoModello', 'parEsterno')) = 4, 1, 0) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaSalva') * (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_DEFINITION LIKE '%vImpronta%');
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ((PARAMETER_NAME IN ('parDifetto', 'parInfoNote') AND DTD_IDENTIFIER = 'varchar(500)') OR (PARAMETER_NAME IN ('parStatoUsura', 'parAccessori', 'parRichieste') AND DTD_IDENTIFIER = 'varchar(1000)')));
SET @ks_dl = COALESCE((SELECT IF(COUNT(*) = 5 AND SUM(CHARACTER_MAXIMUM_LENGTH IN (CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END, 500, CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END)) = 5, IF(SUM(CHARACTER_MAXIMUM_LENGTH = CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END) = 5, 500, 100), 0) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_dm = COALESCE((SELECT IF(SUM(CHARACTER_MAXIMUM_LENGTH <> CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END) > 0, 500, 100) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_ix = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'idx_AziendaTelefonoNorm');
SET @ks_tt = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe');
SET @ks_tg = IF(@ks_tt = 0 OR ((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND CONCAT_WS(' ', COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE) IN ('id int NO', 'AziendeId int NO', 'Nome varchar(60) NO', 'PrezzoChiamata decimal(10,2) NO', 'MinutiCompresi int NO', 'PrezzoScatto decimal(10,2) NO', 'MinutiScatto int NO', 'KmCompresi int NO', 'PrezzoKm decimal(10,2) YES', 'Attiva tinyint NO', 'Predefinita tinyint NO')) = 11 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND INDEX_NAME = 'uq_AziendaNome' AND NON_UNIQUE = 0) = 2), 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 10 AND @ks_base = 24 AND @ks_prima = 3 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_tg = 1 AND @ks_c = @ks_g AND @ks_dl IN (100, 500), 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_tt = 1 AND @ks_g = '111111111111111111111111111' AND @ks_dl = 500 AND @ks_ix = 1 AND @ks_rn = 1 AND @ks_rl = 13, 'ASSISTENZA_LAVORA_VERIFY_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 10, 1, 0) AS PrivilegiOk, IF(@ks_base = 24 AND @ks_eng = 3, 1, 0) AS TabelleDiPartenzaOk, IF(@ks_prima = 3, 1, 0) AS PrimoScriptOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_dl AS LunghezzaTesti, @ks_ix AS IndiceTelefono, @ks_tt AS TabellaTariffe, @ks_rn AS RoutineLavora, @ks_rl AS RoutineAllargate;
```

## 20261227_ASSISTENZA_DB_3_rollback.sql

```sql
-- GESTIONALE-ASSISTENZA-3 (rollback): toglie AssistenzaLavora, le ventisei colonne, il tariffario e l indice, riporta difetto, danni, cose lasciate e nota a 100 lettere e rimette le tre routine della fase 1. Si rifiuta se la lavorazione nuova e gia stata usata: i dati andrebbero persi.
-- Prima, nella stessa finestra:  SET @KeepStoreConfirmAssistenzaLavoraRollback = 1;
-- Esito atteso: ASSISTENZA_LAVORA_ROLLBACK_OK.

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
-- Se utente o database sono diversi (confronto esatto) mette la sessione in SOLA LETTURA e poi si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, 'SELECT ''CONFERMA_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto' AND COLUMN_TYPE = 'varchar(500)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 22) * (SELECT IF(COUNT(*) = 37 AND SUM(PARAMETER_NAME IN ('parNoteOggetto', 'parNuovaMarca', 'parNuovoModello', 'parEsterno')) = 4, 1, 0) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaSalva') * (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_DEFINITION LIKE '%vImpronta%');
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ((PARAMETER_NAME IN ('parDifetto', 'parInfoNote') AND DTD_IDENTIFIER = 'varchar(500)') OR (PARAMETER_NAME IN ('parStatoUsura', 'parAccessori', 'parRichieste') AND DTD_IDENTIFIER = 'varchar(1000)')));
SET @ks_dl = COALESCE((SELECT IF(COUNT(*) = 5 AND SUM(CHARACTER_MAXIMUM_LENGTH IN (CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END, 500, CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END)) = 5, IF(SUM(CHARACTER_MAXIMUM_LENGTH = CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END) = 5, 500, 100), 0) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_dm = COALESCE((SELECT IF(SUM(CHARACTER_MAXIMUM_LENGTH <> CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END) > 0, 500, 100) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_ix = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'idx_AziendaTelefonoNorm');
SET @ks_tt = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe');
SET @ks_tg = IF(@ks_tt = 0 OR ((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND CONCAT_WS(' ', COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE) IN ('id int NO', 'AziendeId int NO', 'Nome varchar(60) NO', 'PrezzoChiamata decimal(10,2) NO', 'MinutiCompresi int NO', 'PrezzoScatto decimal(10,2) NO', 'MinutiScatto int NO', 'KmCompresi int NO', 'PrezzoKm decimal(10,2) YES', 'Attiva tinyint NO', 'Predefinita tinyint NO')) = 11 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND INDEX_NAME = 'uq_AziendaNome' AND NON_UNIQUE = 0) = 2), 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 10 AND @ks_base = 24 AND @ks_prima = 3 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_tg = 1 AND @ks_c = @ks_g AND @ks_dl IN (100, 500), 1, 0);
SET @ks_usate = 0;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND SUBSTRING(@ks_c, 1, 1) = 1, 'SELECT COUNT(*) INTO @ks_x FROM schedadocumenti WHERE Tipo <> 0', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND SUBSTRING(@ks_c, 6, 1) = 1, 'SELECT COUNT(*) INTO @ks_x FROM schedelavorazione WHERE NotaInterna IS NOT NULL', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND SUBSTRING(@ks_c, 7, 1) = 1, 'SELECT COUNT(*) INTO @ks_x FROM schedeinterventoin WHERE Collaudo IS NOT NULL', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND SUBSTRING(@ks_c, 14, 1) = 1, 'SELECT COUNT(*) INTO @ks_x FROM schedeinterventoin WHERE NoteOggetto IS NOT NULL', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND SUBSTRING(@ks_c, 15, 1) = 1, 'SELECT COUNT(*) INTO @ks_x FROM schedeinterventoin WHERE Esterno <> 0', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_tt = 1, 'SELECT COUNT(*) INTO @ks_x FROM schedatariffe', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND SUBSTRING(@ks_c, 10, 1) = 1, 'SELECT COUNT(*) INTO @ks_x FROM schedelavorazione WHERE ImportoDopo IS NOT NULL', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_dm = 500, 'SELECT COUNT(*) INTO @ks_x FROM schedeinterventoin WHERE CHAR_LENGTH(Difetto) > 100 OR CHAR_LENGTH(StatoUsura) > 100 OR CHAR_LENGTH(Accessori) > 100 OR CHAR_LENGTH(InfoNote) > 100 OR CHAR_LENGTH(Richieste) > 255', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1 AND @ks_pre = 1 AND @ks_usate = 0, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_usate = 0, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS AssistenzaLavora;
DROP PROCEDURE IF EXISTS AssistenzaSalva;
DELIMITER $$
CREATE PROCEDURE AssistenzaSalva(IN parId int, IN parVersione int, IN parAziendeId int, IN parOperatoriId int, IN parUtentiId int, IN parNominativo varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCellulare varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parTelefono varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parEmail varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parTipoBeneId int, IN parMarca int, IN parModelliId int, IN parArticolo varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parSeriale1 varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parDifetto varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parStatoUsura varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parAccessori varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parRichieste varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parInfoNote varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parTipoAccordo int, IN parMaxSpesa decimal(12,2), IN parAcconto decimal(12,2), IN parDataPrevista date, IN parGaranzia int, IN parGiorniGaranzia int, IN parDaCompletare int, IN parConsensoOfferte int, IN parPezzi longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parRiparazioni longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parRichiesta char(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parSbloccoTipo int, IN parSblocco varchar(1000) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, OUT parRetVal int)
BEGIN
  DECLARE vId INT DEFAULT NULL;
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vAttesa INT DEFAULT 50;
  DECLARE vNumero INT DEFAULT 0;
  DECLARE vAnno INT DEFAULT 0;
  DECLARE vGiro INT DEFAULT 0;
  DECLARE vDoppio INT DEFAULT 0;
  DECLARE vRipetuta INT DEFAULT 0;
  DECLARE vVersione INT DEFAULT NULL;
  DECLARE vAzienda INT DEFAULT NULL;
  DECLARE vNome VARCHAR(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vIva DECIMAL(15,3) DEFAULT 0;
  DECLARE vE INT DEFAULT 0;
  DECLARE vN INT DEFAULT 0;
  DECLARE vPezzi JSON DEFAULT NULL;
  DECLARE vRip JSON DEFAULT NULL;
  DECLARE vSoglia INT DEFAULT 0;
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
  IF parAziendeId IS NULL OR NOT EXISTS (SELECT 1 FROM aziende a WHERE a.id = parAziendeId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_AZIENDA_NON_VALIDA';
  END IF;
  IF TRIM(COALESCE(parNominativo, '')) = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_IL_NOME';
  END IF;
  IF NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parCellulare USING latin1) USING utf8mb4), '')), '') IS NULL AND NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parTelefono USING latin1) USING utf8mb4), '')), '') IS NULL AND NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parEmail USING latin1) USING utf8mb4), '')), '') IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_UN_RECAPITO';
  END IF;
  IF parTipoBeneId IS NULL OR NOT EXISTS (SELECT 1 FROM schedatipobene b WHERE b.id = parTipoBeneId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_TIPO_NON_VALIDO';
  END IF;
  IF parTipoAccordo IS NULL OR parTipoAccordo NOT IN (1, 2, 3, 4) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_ACCORDO_NON_VALIDO';
  END IF;
  IF COALESCE(parMaxSpesa, 0) < 0 OR COALESCE(parAcconto, 0) < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IMPORTO_NON_VALIDO';
  END IF;
  IF COALESCE(parId, 0) = 0 AND (parRichiesta IS NULL OR CHAR_LENGTH(parRichiesta) <> 36) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RICHIESTA_NON_VALIDA';
  END IF;
  IF parSbloccoTipo IS NOT NULL AND (parSbloccoTipo NOT IN (0, 1, 2) OR (parSbloccoTipo IN (1, 2) AND TRIM(COALESCE(parSblocco, '')) = '')) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_SBLOCCO_NON_VALIDO';
  END IF;
  IF COALESCE(JSON_VALID(COALESCE(NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parPezzi USING latin1) USING utf8mb4), '')), ''), '[]')), 0) = 0 OR COALESCE(JSON_VALID(COALESCE(NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parRiparazioni USING latin1) USING utf8mb4), '')), ''), '[]')), 0) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_ELENCHI_NON_VALIDI';
  END IF;
  SET vPezzi = CAST(COALESCE(NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parPezzi USING latin1) USING utf8mb4), '')), ''), '[]') AS JSON);
  SET vRip = CAST(COALESCE(NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parRiparazioni USING latin1) USING utf8mb4), '')), ''), '[]') AS JSON);
  IF JSON_TYPE(vPezzi) <> 'ARRAY' OR JSON_TYPE(vRip) <> 'ARRAY' OR JSON_LENGTH(vPezzi) > 20 OR JSON_LENGTH(vRip) > 30 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_ELENCHI_NON_VALIDI';
  END IF;
  SELECT COALESCE(SUM(IF(TRIM(COALESCE(j.Descrizione, '')) = '', 1, 0)), 0) INTO vE FROM JSON_TABLE(vPezzi, '$[*]' COLUMNS (Riga FOR ORDINALITY, Descrizione VARCHAR(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Descrizione' NULL ON EMPTY NULL ON ERROR)) j;
  IF vE > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_PEZZO_SENZA_NOME';
  END IF;
  SELECT COUNT(*), COUNT(DISTINCT j.VarianteId), COALESCE(SUM(IF(v.id IS NULL OR COALESCE(j.Prezzo, 0) < 0, 1, 0)), 0) INTO vN, vGiro, vE FROM JSON_TABLE(vRip, '$[*]' COLUMNS (VarianteId INT PATH '$.VarianteId' NULL ON EMPTY NULL ON ERROR, Prezzo DECIMAL(12,2) PATH '$.Prezzo' NULL ON EMPTY NULL ON ERROR)) j LEFT JOIN schedatipobenevariante v ON v.id = j.VarianteId AND v.schedatipobeneid = parTipoBeneId;
  IF vE > 0 OR vN <> vGiro THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RIPARAZIONE_NON_VALIDA';
  END IF;
  IF vN = 0 AND NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parDifetto USING latin1) USING utf8mb4), '')), '') IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_IL_DIFETTO';
  END IF;
  SET vGiro = 0;
  SET SESSION innodb_lock_wait_timeout = 5;
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET vTrn = 1;
  SELECT COALESCE(MAX(i.Valore), 0) INTO vIva FROM iva i WHERE i.id IN (SELECT d.IvaVId FROM ivadefault d WHERE CURDATE() BETWEEN d.Dal AND d.Al);
  IF vN > 0 AND vIva <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IVA_NON_TROVATA';
  END IF;
  IF COALESCE(parId, 0) = 0 THEN
    SET vAnno = YEAR(CURDATE());
    giri: LOOP
      SELECT MAX(s.id), MAX(s.AziendeId), MAX(s.Nominativo) INTO vId, vAzienda, vNome FROM schedeinterventoin s WHERE s.Richiesta = parRichiesta;
      IF vId IS NOT NULL THEN
        SET vRipetuta = 1;
        LEAVE giri;
      END IF;
      IF vGiro >= 5 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_OCCUPATA_RIPROVARE';
      END IF;
      SET vGiro = vGiro + 1;
      SELECT COALESCE(MAX(s.NumIntervento), 0) + 1 INTO vNumero FROM schedeinterventoin s WHERE s.AziendeId = parAziendeId AND s.AnnoIntervento = vAnno;
      SELECT COALESCE(MAX(IF(i.Valore REGEXP '^[0-9]{1,9}$', CAST(i.Valore AS UNSIGNED), 0)), 0) INTO vSoglia FROM schedaimpostazioni i WHERE i.AziendeId = parAziendeId AND i.NomeComputer = '' AND i.Chiave = CONCAT('ProssimoNumero', vAnno);
      IF vSoglia > vNumero THEN
        SET vNumero = vSoglia;
      END IF;
      SET vDoppio = 0;
      BEGIN
        DECLARE CONTINUE HANDLER FOR 1062 SET vDoppio = 1;
        INSERT INTO schedeinterventoin (AziendeId, NumUnivoco, NumIntervento, AnnoIntervento, DataIngresso, OperatoriId, Privacy, Richiesta, Versione, SbloccoTipo, SbloccoCifrato, DataPrevista, UtentiId, Nominativo, Telefono, Cellulare, CellulareNorm, Email, Garanzia, TipoBeneId, Marca, ModelliId, Articolo, Seriale1, Accessori, StatoUsura, Difetto, Richieste, InfoNote, MaxSpesa, Acconto, TipoAccordo, GiorniGaranzia, DaCompletare, ConsensoOfferte)
        VALUES (parAziendeId, LEFT(SHA2(CONCAT(UUID(), RAND(), parRichiesta), 256), 8), vNumero, vAnno, CURDATE(), COALESCE(parOperatoriId, 0), 1, parRichiesta, 0, IF(parSbloccoTipo IN (1, 2), parSbloccoTipo, 0), IF(parSbloccoTipo IN (1, 2), TRIM(parSblocco), NULL), parDataPrevista, NULLIF(parUtentiId, 0), TRIM(CONVERT(CONVERT(parNominativo USING latin1) USING utf8mb4)), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parTelefono USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parCellulare USING latin1) USING utf8mb4), '')), ''), NULLIF(REGEXP_REPLACE(COALESCE(parCellulare, ''), '[^0-9]', ''), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parEmail USING latin1) USING utf8mb4), '')), ''), COALESCE(parGaranzia, 0), parTipoBeneId, NULLIF(parMarca, 0), NULLIF(parModelliId, 0), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parArticolo USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parSeriale1 USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parAccessori USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parStatoUsura USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parDifetto USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parRichieste USING latin1) USING utf8mb4), '')), ''), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parInfoNote USING latin1) USING utf8mb4), '')), ''), COALESCE(parMaxSpesa, 0), COALESCE(parAcconto, 0), parTipoAccordo, parGiorniGaranzia, IF(COALESCE(parDaCompletare, 0) = 0, 0, 1), parConsensoOfferte);
      END;
      IF vDoppio = 0 THEN
        SET vId = LAST_INSERT_ID();
        LEAVE giri;
      END IF;
    END LOOP;
    IF vRipetuta = 1 THEN
      IF vAzienda <> parAziendeId OR NOT (vNome <=> TRIM(CONVERT(CONVERT(parNominativo USING latin1) USING utf8mb4))) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RICHIESTA_GIA_USATA';
      END IF;
    ELSE
      INSERT INTO schedelavorazione (SchedaId, StatoInterventoId, Data, OperatoriId, InSede, Costo) VALUES (vId, -1, NOW(), COALESCE(parOperatoriId, 0), 1, 0);
    END IF;
  ELSE
    BEGIN
      DECLARE EXIT HANDLER FOR 3572 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_OCCUPATA_RIPROVARE';
      SELECT MAX(s.AziendeId), MAX(s.Versione), COUNT(*) INTO vAzienda, vVersione, vE FROM schedeinterventoin s WHERE s.id = parId FOR UPDATE NOWAIT;
    END;
    IF vE = 0 OR NOT (vAzienda <=> parAziendeId) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_INESISTENTE';
    END IF;
    IF NOT (vVersione <=> parVersione) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_SCHEDA_CAMBIATA';
    END IF;
    IF EXISTS (SELECT 1 FROM schedelavorazione l WHERE l.SchedaId = parId AND l.StatoInterventoId = -2) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_GIA_CONSEGNATA';
    END IF;
    IF EXISTS (SELECT 1 FROM schedeinterventopezzi p WHERE p.SchedaId = parId AND p.Reso <> 0) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_PEZZI_GIA_RESI';
    END IF;
    UPDATE schedeinterventoin SET DataPrevista = parDataPrevista, UtentiId = NULLIF(parUtentiId, 0), Nominativo = TRIM(CONVERT(CONVERT(parNominativo USING latin1) USING utf8mb4)), Telefono = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parTelefono USING latin1) USING utf8mb4), '')), ''), Cellulare = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parCellulare USING latin1) USING utf8mb4), '')), ''), CellulareNorm = NULLIF(REGEXP_REPLACE(COALESCE(parCellulare, ''), '[^0-9]', ''), ''), Email = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parEmail USING latin1) USING utf8mb4), '')), ''), Garanzia = COALESCE(parGaranzia, 0), TipoBeneId = parTipoBeneId, Marca = NULLIF(parMarca, 0), ModelliId = NULLIF(parModelliId, 0), Articolo = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parArticolo USING latin1) USING utf8mb4), '')), ''), Seriale1 = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parSeriale1 USING latin1) USING utf8mb4), '')), ''), Accessori = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parAccessori USING latin1) USING utf8mb4), '')), ''), StatoUsura = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parStatoUsura USING latin1) USING utf8mb4), '')), ''), Difetto = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parDifetto USING latin1) USING utf8mb4), '')), ''), Richieste = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parRichieste USING latin1) USING utf8mb4), '')), ''), InfoNote = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parInfoNote USING latin1) USING utf8mb4), '')), ''), MaxSpesa = COALESCE(parMaxSpesa, 0), Acconto = COALESCE(parAcconto, 0), TipoAccordo = parTipoAccordo, GiorniGaranzia = parGiorniGaranzia, DaCompletare = IF(COALESCE(parDaCompletare, 0) = 0, 0, 1), ConsensoOfferte = parConsensoOfferte, SbloccoTipo = IF(parSbloccoTipo IS NULL, SbloccoTipo, IF(parSbloccoTipo IN (1, 2), parSbloccoTipo, 0)), SbloccoCifrato = IF(parSbloccoTipo IS NULL, SbloccoCifrato, IF(parSbloccoTipo IN (1, 2), TRIM(parSblocco), NULL)), Versione = Versione + 1 WHERE id = parId;
    DELETE FROM schedeinterventopezzi WHERE SchedaId = parId;
    DELETE FROM schedainterventoin_varianti WHERE schedeinterventoinid = parId;
    SET vId = parId;
  END IF;
  IF vRipetuta = 0 THEN
    INSERT INTO schedeinterventopezzi (SchedaId, Progressivo, Descrizione)
    SELECT vId, j.Riga, LEFT(TRIM(j.Descrizione), 100) FROM JSON_TABLE(vPezzi, '$[*]' COLUMNS (Riga FOR ORDINALITY, Descrizione VARCHAR(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Descrizione' NULL ON EMPTY NULL ON ERROR)) j ORDER BY j.Riga;
    INSERT INTO schedainterventoin_varianti (schedeinterventoinid, Schedatipobenevarianteid, Variante, PrezzoManuale, PrezzoManualeIvato, ivavalore)
    SELECT vId, v.id, v.Variante, IF(j.Prezzo IS NULL, NULL, ROUND(j.Prezzo / (1 + vIva / 100), 3)), j.Prezzo, vIva FROM JSON_TABLE(vRip, '$[*]' COLUMNS (VarianteId INT PATH '$.VarianteId' NULL ON EMPTY NULL ON ERROR, Prezzo DECIMAL(12,2) PATH '$.Prezzo' NULL ON EMPTY NULL ON ERROR)) j JOIN schedatipobenevariante v ON v.id = j.VarianteId;
  END IF;
  COMMIT;
  SET vTrn = 0;
  SET SESSION innodb_lock_wait_timeout = vAttesa;
  SET parRetVal = vId;
END$$
DELIMITER ;
SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS Newschedeinterventoin;
DELIMITER $$
CREATE PROCEDURE Newschedeinterventoin(IN parAziendeId int, IN parNumUnivoco varchar(8), IN parNumIntervento int, IN parDataIngresso date, IN parDataPrevista date, IN parUtentiId int, IN parOperatoriId int, IN parNominativo varchar(150), IN parPiva varchar(16), IN parTelefono varchar(20), IN parCellulare varchar(20), IN parGaranzia int, IN parDocAcquisto varchar(15), IN parNumero varchar(50), IN parDataDoc date, IN parSms int, IN parNumSms varchar(20), IN parbackupdati int, IN parelencobackup varchar(255), IN parTipoBeneId int, IN parMarca int, IN parArticolo varchar(100), IN parSeriale1 varchar(50), IN parSeriale2 varchar(50), IN parInfoVarianti varchar(50), IN parAccessori varchar(100), IN parStatoUsura varchar(100), IN parDifetto varchar(100), IN parPassword varchar(100), IN parFirma mediumblob, IN parCostoMinimo double(15,3), IN parMaxSpesa double(15,3), IN parAcconto double(15,3), IN parAvviso int, IN parPrivacy int, IN parInfoNote varchar(100), OUT parRetVal int)
BEGIN
  INSERT INTO schedeinterventoin SET
    `AziendeId` = parAziendeId,
    `NumUnivoco` = parNumUnivoco,
    `NumIntervento` = parNumIntervento,
    `DataIngresso` = parDataIngresso,
    `DataPrevista` = parDataPrevista,
    `UtentiId` = parUtentiId,
    `OperatoriId` = parOperatoriId,
    `Nominativo` = parNominativo,
    `Piva` = parPiva,
    `Telefono` = parTelefono,
    `Cellulare` = parCellulare,
    `Garanzia` = parGaranzia,
    `DocAcquisto` = parDocAcquisto,
    `Numero` = parNumero,
    `DataDoc` = parDataDoc,
    `Sms` = parSms,
    `NumSms` = parNumSms,
    `backupdati` = parbackupdati,
    `elencobackup` = parelencobackup,
    `TipoBeneId` = parTipoBeneId,
    `Marca` = parMarca,
    `Articolo` = parArticolo,
    `Seriale1` = parSeriale1,
    `Seriale2` = parSeriale2,
    `InfoVarianti` = parInfoVarianti,
    `Accessori` = parAccessori,
    `StatoUsura` = parStatoUsura,
    `Difetto` = parDifetto,
    `Password` = parPassword,
    `Firma` = parFirma,
    `CostoMinimo` = parCostoMinimo,
    `MaxSpesa` = parMaxSpesa,
    `Acconto` = parAcconto,
    `Avviso` = parAvviso,
    `Privacy` = parPrivacy,
    `InfoNote` = parInfoNote,
    `AnnoIntervento` = YEAR(parDataIngresso),
    `CellulareNorm` = NULLIF(REGEXP_REPLACE(COALESCE(parCellulare, ''), '[^0-9]', ''), '')
;
  SET parRetVal = LAST_INSERT_ID();
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS Modschedeinterventoin;
DELIMITER $$
CREATE PROCEDURE Modschedeinterventoin(IN parAziendeId int, IN parNumUnivoco varchar(8), IN parNumIntervento int, IN parDataIngresso date, IN parDataPrevista date, IN parUtentiId int, IN parOperatoriId int, IN parNominativo varchar(150), IN parPiva varchar(16), IN parTelefono varchar(20), IN parCellulare varchar(20), IN parGaranzia int, IN parDocAcquisto varchar(15), IN parNumero varchar(50), IN parDataDoc date, IN parSms int, IN parNumSms varchar(20), IN parbackupdati int, IN parelencobackup varchar(255), IN parTipoBeneId int, IN parMarca int, IN parArticolo varchar(100), IN parSeriale1 varchar(50), IN parSeriale2 varchar(50), IN parInfoVarianti varchar(50), IN parAccessori varchar(100), IN parStatoUsura varchar(100), IN parDifetto varchar(100), IN parPassword varchar(100), IN parFirma mediumblob, IN parCostoMinimo double(15,3), IN parMaxSpesa double(15,3), IN parAcconto double(15,3), IN parAvviso int, IN parPrivacy int, IN parInfoNote varchar(100), IN parID int, OUT parRetVal int)
BEGIN
  UPDATE schedeinterventoin SET
    `AziendeId` = parAziendeId,
    `NumUnivoco` = parNumUnivoco,
    `NumIntervento` = parNumIntervento,
    `DataIngresso` = parDataIngresso,
    `DataPrevista` = parDataPrevista,
    `UtentiId` = parUtentiId,
    `OperatoriId` = parOperatoriId,
    `Nominativo` = parNominativo,
    `Piva` = parPiva,
    `Telefono` = parTelefono,
    `Cellulare` = parCellulare,
    `Garanzia` = parGaranzia,
    `DocAcquisto` = parDocAcquisto,
    `Numero` = parNumero,
    `DataDoc` = parDataDoc,
    `Sms` = parSms,
    `NumSms` = parNumSms,
    `backupdati` = parbackupdati,
    `elencobackup` = parelencobackup,
    `TipoBeneId` = parTipoBeneId,
    `Marca` = parMarca,
    `Articolo` = parArticolo,
    `Seriale1` = parSeriale1,
    `Seriale2` = parSeriale2,
    `InfoVarianti` = parInfoVarianti,
    `Accessori` = parAccessori,
    `StatoUsura` = parStatoUsura,
    `Difetto` = parDifetto,
    `Password` = parPassword,
    `Firma` = parFirma,
    `CostoMinimo` = parCostoMinimo,
    `MaxSpesa` = parMaxSpesa,
    `Acconto` = parAcconto,
    `Avviso` = parAvviso,
    `Privacy` = parPrivacy,
    `InfoNote` = parInfoNote,
    `CellulareNorm` = NULLIF(REGEXP_REPLACE(COALESCE(parCellulare, ''), '[^0-9]', ''), ''),
    `Versione` = `Versione` + 1
 WHERE ID = parID;
  SET parRetVal = parID;
END$$
DELIMITER ;
SET SESSION sql_mode = @ks_sql_mode_prima;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0 AND @ks_ix = 1, 'ALTER TABLE schedeinterventoin DROP KEY idx_AziendaTelefonoNorm', 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0 AND @ks_dm = 500, 'ALTER TABLE schedeinterventoin MODIFY COLUMN Difetto varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL, MODIFY COLUMN StatoUsura varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL, MODIFY COLUMN Accessori varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL, MODIFY COLUMN InfoNote varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL, MODIFY COLUMN Richieste varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 1, 1) = 1, 'ALTER TABLE schedadocumenti DROP COLUMN Tipo', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 2, 1) = 1, 'ALTER TABLE schedadocumenti DROP COLUMN CostoInterno', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 3, 1) = 1, 'ALTER TABLE schedadocumenti DROP COLUMN Minuti', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 4, 1) = 1, 'ALTER TABLE schedadocumenti DROP COLUMN Data', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 5, 1) = 1, 'ALTER TABLE schedadocumenti DROP COLUMN OperatoriId', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 6, 1) = 1, 'ALTER TABLE schedelavorazione DROP COLUMN NotaInterna', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 7, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN Collaudo', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 8, 1) = 1, 'ALTER TABLE schedadocumenti DROP COLUMN DaPrezzare', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 9, 1) = 1, 'ALTER TABLE schedelavorazione DROP COLUMN RigaId', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 10, 1) = 1, 'ALTER TABLE schedelavorazione DROP COLUMN ImportoPrima', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 11, 1) = 1, 'ALTER TABLE schedelavorazione DROP COLUMN ImportoDopo', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 12, 1) = 1, 'ALTER TABLE schedelavorazione DROP COLUMN ModoConsenso', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 13, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN TelefonoNorm', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 14, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN NoteOggetto', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 15, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN Esterno', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 16, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN Indirizzo', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 17, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN Referente', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 18, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN Appuntamento', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 19, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN Contratto', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 20, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN TariffaNome', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 21, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN PrezzoChiamata', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 22, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN MinutiCompresi', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 23, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN PrezzoScatto', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 24, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN MinutiScatto', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 25, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN KmCompresi', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 26, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN PrezzoKm', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 27, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN Impronta', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(@ks_tt = 1, 'DROP TABLE schedatariffe', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'DaPrezzare' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'RigaId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoPrima' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ImportoDopo' AND COLUMN_TYPE = 'decimal(12,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'ModoConsenso' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TelefonoNorm' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'NoteOggetto' AND COLUMN_TYPE = 'varchar(500)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Esterno' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Indirizzo' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Appuntamento' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Contratto' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'TariffaNome' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoChiamata' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoScatto' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'MinutiScatto' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'KmCompresi' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'PrezzoKm' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 22) * (SELECT IF(COUNT(*) = 37 AND SUM(PARAMETER_NAME IN ('parNoteOggetto', 'parNuovaMarca', 'parNuovoModello', 'parEsterno')) = 4, 1, 0) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaSalva') * (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_DEFINITION LIKE '%vImpronta%');
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME IN ('AssistenzaSalva', 'Newschedeinterventoin', 'Modschedeinterventoin') AND ((PARAMETER_NAME IN ('parDifetto', 'parInfoNote') AND DTD_IDENTIFIER = 'varchar(500)') OR (PARAMETER_NAME IN ('parStatoUsura', 'parAccessori', 'parRichieste') AND DTD_IDENTIFIER = 'varchar(1000)')));
SET @ks_dl = COALESCE((SELECT IF(COUNT(*) = 5 AND SUM(CHARACTER_MAXIMUM_LENGTH IN (CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END, 500, CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END)) = 5, IF(SUM(CHARACTER_MAXIMUM_LENGTH = CASE WHEN COLUMN_NAME IN ('Difetto', 'InfoNote') THEN 500 ELSE 1000 END) = 5, 500, 100), 0) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_dm = COALESCE((SELECT IF(SUM(CHARACTER_MAXIMUM_LENGTH <> CASE WHEN COLUMN_NAME = 'Richieste' THEN 255 ELSE 100 END) > 0, 500, 100) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Difetto', 'StatoUsura', 'Accessori', 'InfoNote', 'Richieste')), 0);
SET @ks_ix = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'idx_AziendaTelefonoNorm');
SET @ks_tt = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe');
SET @ks_tg = IF(@ks_tt = 0 OR ((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND CONCAT_WS(' ', COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE) IN ('id int NO', 'AziendeId int NO', 'Nome varchar(60) NO', 'PrezzoChiamata decimal(10,2) NO', 'MinutiCompresi int NO', 'PrezzoScatto decimal(10,2) NO', 'MinutiScatto int NO', 'KmCompresi int NO', 'PrezzoKm decimal(10,2) YES', 'Attiva tinyint NO', 'Predefinita tinyint NO')) = 11 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedatariffe' AND INDEX_NAME = 'uq_AziendaNome' AND NON_UNIQUE = 0) = 2), 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 10 AND @ks_base = 24 AND @ks_prima = 3 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_tg = 1 AND @ks_c = @ks_g AND @ks_dl IN (100, 500), 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_tt = 0 AND @ks_c = '000000000000000000000000000' AND @ks_rn = 0 AND @ks_rl = 0 AND @ks_dl = 100 AND @ks_dm = 100, 'ASSISTENZA_LAVORA_ROLLBACK_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 10, 1, 0) AS PrivilegiOk, IF(@ks_base = 24 AND @ks_eng = 3, 1, 0) AS TabelleDiPartenzaOk, IF(@ks_prima = 3, 1, 0) AS PrimoScriptOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_dl AS LunghezzaTesti, @ks_ix AS IndiceTelefono, @ks_tt AS TabellaTariffe, @ks_rn AS RoutineLavora, @ks_rl AS RoutineAllargate;
SET @KeepStoreConfirmAssistenzaLavoraRollback = NULL;
```
