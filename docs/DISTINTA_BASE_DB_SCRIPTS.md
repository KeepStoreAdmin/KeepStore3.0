# Distinta base: script del database (GESTIONALE-DISTINTA-BASE-DB-1A)

Prima fase della nuova «Distinta base» del gestionale ([progetto](decisioni/GESTIONALE-DISTINTA-BASE-1A.md)): solo database. Le maschere arrivano con un task successivo; finché non arrivano, il programma di oggi continua a funzionare come prima.

**Stato:** provato sul LAB (copia di `taikun` del 23/12/2026) con `Tools/Test-DistintaBaseDb.ps1`. **Eseguito su `taikun` dal PO il 24/12/2026** (esito `DISTINTA_BASE_DB_VERIFY_OK`); gli altri database li allinea Enzo.

## 1. Che cosa aggiunge

| Oggetto | Che cosa fa |
|---|---|
| 4 colonne, 2 indici | Tipo della distinta sulla testata; righe di costo (descrizione, costo) e nota sulle righe. Nessuna tabella nuova. |
| `vdistintabaserighe` | Una riga per ogni riga di distinta, con costo unitario, costo di riga e disponibilità del componente. Serve anche per «Dove è usato». |
| `vdistintabasetestata` | Una riga per ogni prodotto con distinta: tipo, costo, prezzo del listino 1, margine, «puoi farne», avvisi. È l'elenco della maschera. |
| `DistintaBaseSalva` | Salva una distinta intera (testata e righe) in un colpo solo, con tutti i controlli. |
| `DistintaBaseElimina` | Elimina una distinta. |
| `DistintaBaseRicalcolaCosti` | Riporta il costo di tutte le distinte nuove in `articoli_costi`, la stessa tabella di «Valore Magazzino». |
| `DistintaBasePrezzi` | Calcola i prezzi di vendita del prodotto (anteprima) e, se richiesto, li scrive nei listini scelti. |
| `Newarticoli_distinta`, `DelDistinta` | Restano come sono; in testa hanno solo un rifiuto: un programma vecchio non può modificare una distinta salvata dal programma nuovo. |

## 2. Come si esegue

1. In SQLyog collegarsi a `taikun` **con l'utente `ks_taikun`** (il titolo della finestra mostra `ks_taikun@...`), mai `ADMINROOT`. Attivare «Halt on error».
2. Eseguire, uno alla volta e nell'ordine: **preflight** (sola lettura), **forward**, **routine**, **verify** (sola lettura). Ogni blocco finisce con un esito `DISTINTA_BASE_DB_..._OK`; con `STOP` o con un errore `KEEPSTORE_STOP_...` ci si ferma e si mandano a Claude le tabelle mostrate.
3. **Riavviare i gestionali**: all'avvio il programma rilegge i parametri delle routine nuove.
4. Gli altri database li allinea Enzo col suo programma, partendo da `taikun`.

Ogni blocco controlla da solo database e utente (confronto esatto): se non sono quelli prescritti non scrive nulla. I blocchi sono ripetibili. Il blocco **rollback** rimette tutto com'era; chiede la conferma `SET @KeepStoreConfirmDistintaBaseRollback = 1;` e si rifiuta se esistono distinte salvate col metodo nuovo (prima si eliminano dal programma).

## 3. Campi nuovi (dichiarazione per Enzo)

| Tabella | Campo | Tipo | Predefinito | NULL | Significato |
|---|---|---|---|---|---|
| `articoli_padcom` | `TipoDistinta` | `char(1)` utf8mb4 | `NULL` | sì | `K` kit da vendere, `A` prodotto da assemblare, `S` solo calcolo del costo; `NULL` = nessuna distinta nuova. |
| `articoli_distinta` | `Descrizione` | `varchar(100)` utf8mb4 | `NULL` | sì | Testo della riga di costo (manodopera, imballo...). Vuoto nelle righe con un articolo. |
| `articoli_distinta` | `Costo` | `decimal(15,5)` | `0.00000` | no | Costo unitario della riga di costo. Zero nelle righe con un articolo. |
| `articoli_distinta` | `Note` | `varchar(200)` utf8mb4 | `NULL` | sì | Nota libera della riga. |

Indici (non unici): `articoli_padcom.idx_ArticoliId (articoliid)`, `articoli_distinta.idx_ArticoliId (ArticoliId)`.

Una **riga di costo** è una riga di `articoli_distinta` con `ArticoliId = 0`. Le distinte nuove hanno sempre `articoli_padcom.Tipo = 'C'`: così un PC col programma vecchio non le mostra nelle sue liste e non può rovinarle.

## 4. Regole

- **Costo di un componente:** `articoli_costi.CostoValorizzazione` (lo stesso di «Valore Magazzino») se maggiore di zero; altrimenti `articoli.PrezzoAcquisto` se maggiore di zero; altrimenti zero, e l'elenco lo segnala in `ComponentiSenzaCosto`.
- **Costo del prodotto:** somma di quantità per costo unitario di tutte le righe. A ogni salvataggio ed eliminazione viene riportato in `articoli_costi` (con `DataUltimoCosto` vuota) per tutte le distinte nuove, anche quelle che contengono il prodotto modificato.
- **«Puoi farne»:** il minimo, fra i componenti, di disponibile diviso quantità (magazzino 1; disponibile = giacenza meno impegnata, mai sotto zero). Le righe di costo non contano. Per il tipo `S` è vuoto.
- **Livelli:** una distinta può contenere prodotti con distinta fino a 5 livelli; i cicli sono rifiutati.
- **Prezzi** (`DistintaBasePrezzi`), tre metodi, a 8 decimali come il resto dei listini; scrive solo i listini indicati:
  - `R` ricarico: prezzo di vendita = costo × (1 + ricarico/100); gli sconti del listino restano.
  - `S` somma dei componenti: somma dei prezzi netti dei componenti nello stesso listino (le righe di costo entrano al costo), meno lo sconto kit; gli sconti del prodotto vanno a zero.
  - `M` a mano: il prezzo netto è quello indicato; gli sconti del prodotto vanno a zero.

## 5. Come le chiama il programma

Mai dentro una transazione aperta dal programma: le routine aprono e chiudono la propria (si usano `ExecStoreNoTrn` e `GetDatatable`).

- `DistintaBaseSalva(parArticoliId, parTipoDistinta, parRighe, OUT parRetVal)`: `parRighe` è un testo JSON, una voce per riga nell'ordine voluto: `[{"ArticoliId":123,"Qnt":2,"Note":"..."},{"ArticoliId":0,"Qnt":1,"Descrizione":"Manodopera","Costo":1.25}]`. Restituisce il numero di righe salvate. Sostituisce tutte le righe precedenti.
- `DistintaBaseElimina(parArticoliId, OUT parRetVal)`: restituisce il numero di righe eliminate.
- `DistintaBaseRicalcolaCosti()`: nessun parametro.
- `DistintaBasePrezzi(parArticoliId, parMetodo, parScontoKit, parListini, parScrivi)`: `parListini` è un testo JSON, una voce per listino scelto: `[{"NListino":1,"Valore":75}]` (`Valore` = ricarico per `R`, prezzo netto per `M`, non serve per `S`). Con `parScrivi = 0` è solo anteprima; con `1` scrive. Restituisce una riga per ogni listino dell'articolo, con prezzi attuali e nuovi, differenza, ivato, ricarico e margine.

In caso di errore la routine non scrive nulla e risponde con un codice `KEEPSTORE_DISTINTA_...`, che la maschera traduce in una frase: `ARTICOLO_INESISTENTE`, `TIPO_NON_VALIDO`, `RIGHE_NON_VALIDE`, `SENZA_RIGHE`, `TROPPE_RIGHE`, `COMPONENTE_NON_VALIDO`, `QUANTITA_NON_VALIDA`, `RIGA_DI_COSTO_NON_VALIDA`, `TESTO_TROPPO_LUNGO`, `COMPONENTE_UGUALE_AL_PADRE`, `COMPONENTE_INESISTENTE`, `COMPONENTE_RIPETUTO`, `CICLO`, `TROPPI_LIVELLI`, `OCCUPATA_RIPROVARE`, `INESISTENTE`, `METODO_NON_VALIDO`, `SCONTO_NON_VALIDO`, `LISTINI_NON_VALIDI`, `LISTINO_NON_VALIDO`, `LISTINO_RIPETUTO`, `LISTINO_MANCANTE`, `VALORE_NON_VALIDO`, `COMPONENTE_SENZA_LISTINO`, `IVA_MANCANTE`, `PREZZO_FUORI_MISURA`, `NUOVA_AGGIORNARE_IL_PROGRAMMA`.

## 6. Limiti dichiarati

- Dopo «Aggiorna costi» di «Valore Magazzino», un prodotto con distinta che ha anche fatture di acquisto torna al costo di acquisto fino al prossimo salvataggio di una distinta o alla prossima chiamata di `DistintaBaseRicalcolaCosti`. Si chiude col task `GESTIONALE-COSTI-ARTICOLI-1A`.
- Le distinte fatte col programma vecchio restano dove sono e si vedono nell'elenco con il tipo vuoto: diventano nuove al primo salvataggio dalla maschera nuova.
- Un PC col programma vecchio che, dalla scheda articolo, rimette «Padre» su un prodotto con distinta nuova lo rivede nella lista vecchia: può aprirlo ma non salvarlo (rifiuto), mentre «Elimina» della lista vecchia ne cancella le righe. Per questo i PC si aggiornano tutti insieme.
- L'attesa fra due salvataggi contemporanei (10 secondi, poi `OCCUPATA_RIPROVARE`) non è provabile con lo strumento del LAB, che lavora una sessione alla volta; sono provati presa e rilascio del blocco, anche dopo un errore.

## 20261224_DISTINTA_BASE_DB_1A_preflight.sql

```sql
-- GESTIONALE-DISTINTA-BASE-DB-1A (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1 e DISTINTA_BASE_DB_PREFLIGHT_OK. Con STOP o con un errore KEEPSTORE_STOP: fermarsi e mandare a Claude le tabelle mostrate.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi di Newarticoli_distinta e DelDistinta sono stati letti da taikun (copia del 23/12/2026): se il corpo
-- non e leggibile dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-24 00:00:00';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, @@server_uuid AS ServerUuid, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Descrizione1', 'Abilitato', 'PrezzoAcquisto')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('id', 'articoliid', 'Tipo')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'DataOperazione')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoMedio', 'UltimoCosto', 'CostoValorizzazione', 'DataUltimoCosto', 'DataCalcolo')) OR (TABLE_NAME = 'articoli_listini' AND COLUMN_NAME IN ('id', 'ArticoliId', 'NListino', 'PrezzoAcquisto', 'Ricarico', 'PrezzoVendita', 'sconto1', 'sconto2', 'iva', 'Prezzo', 'PrezzoIvato', 'PrezzoRC')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'iva' AND COLUMN_NAME IN ('id', 'Valore'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('articoli', 'articoli_padcom', 'articoli_distinta', 'articoli_costi', 'articoli_listini', 'articoli_giacenze', 'iva') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta' AND COLUMN_TYPE = 'char(1)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_i1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j1 = IF(@ks_i1 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_i2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j2 = IF(@ks_i2 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe');
SET @ks_w1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe') = 'id,pArticoliId,ArticoliId,RigaDiCosto,Codice,Descrizione,Qnt,CostoUnitario,CostoRiga,Disponibile,Abilitato,HaDistinta,Note,DataOperazione,CodicePadre,DescrizionePadre', 1, 0);
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata');
SET @ks_w2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata') = 'id,Codice,Descrizione1,Abilitato,TipoDistinta,Righe,Costo,PrezzoListino1,PrezzoIvatoListino1,Margine,PuoiFarne,Giacenza,ComponentiDisattivati,ComponentiSenzaCosto,CostoSalvato,DataCalcoloCosto,DataOperazione', 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('DistintaBaseRicalcolaCosti|5727453e272ef82be8f895b614f1f688c312e0111b26cc6ed9d02c4f22339a2e|45816bcbe25aca48f1fb2543376fe9422d0e8321c505eae62e2d5d9ed78310b2', 'DistintaBaseSalva|8bf1f0b76c7079fcf315650ac11986e77133c288fe84ae1fb6a44189621e0fbd|cb420ece168c6a2618f01a799f096f47a9ab4c9a6dd09f247d85ceb82ab4c5f8', 'DistintaBaseElimina|e5811aca1de68dc515b8ae58fbad4ebf07e87c3adb15bc6e96b4f81750d7c682|e5f9a7db89073f6ad326b74c66b91d53920fc98297350cdcf3955a6b2a77dbdd', 'DistintaBasePrezzi|23e63eb52acd3610b5e46b8a4082ecaf3990c431ec01bbff97108195dd68c014|80ef53a1eec0b9a471cdf1af0083cd025a4f75b47cf3e58c08784b7e4a756b1d'));
SET @ks_op = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|daa37eeb40beb32a4f086d129d6c2ec031635beaa089524f7193a4cd5cbbd0cc', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|92f2251a2840cd61979e1ac4f29446e8f20d024b825f1ad10e352e62d01517cd') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|nascosto', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|nascosto'))));
SET @ks_rg = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|52906369dbb46ba6da063fc8c099ba4857c73645ed1155015f8fd9d8b587208d', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|9b8dc91af851bd8851299e262b38fcdc4e5138b6a20d94ecce86679d5b9e9224'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 38 AND @ks_eng = 7 AND (@ks_c1 = 0 OR @ks_g1 = 1) AND (@ks_c2 = 0 OR @ks_g2 = 1) AND (@ks_c3 = 0 OR @ks_g3 = 1) AND (@ks_c4 = 0 OR @ks_g4 = 1) AND (@ks_i1 = 0 OR @ks_j1 = 1) AND (@ks_i2 = 0 OR @ks_j2 = 1) AND (@ks_v1 = 0 OR @ks_w1 = 1) AND (@ks_v2 = 0 OR @ks_w2 = 1) AND @ks_op = 2 AND @ks_ro + @ks_rg = 2, 1, 0);
SELECT @ks_verok AS VersioneOk, IF(@ks_priv = 13, 1, 0) AS PrivilegiOk, IF(@ks_base = 38 AND @ks_eng = 7, 1, 0) AS TabelleDiPartenzaOk,
       CONCAT(@ks_c1, @ks_c2, @ks_c3, @ks_c4) AS ColonneNuovePresenti, CONCAT(@ks_g1, @ks_g2, @ks_g3, @ks_g4) AS ColonneNuoveGiuste,
       CONCAT(@ks_i1, @ks_i2) AS IndiciPresenti, CONCAT(@ks_j1, @ks_j2) AS IndiciGiusti, CONCAT(@ks_v1, @ks_v2) AS VistePresenti, CONCAT(@ks_w1, @ks_w2) AS VisteGiuste,
       @ks_rp AS RoutineNuovePresenti, @ks_rn AS RoutineNuoveGiuste_su_4, @ks_ro AS RoutineVecchieDiPartenza, @ks_rg AS RoutineVecchieColRifiuto_su_2,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'DISTINTA_BASE_DB_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SELECT r.ROUTINE_NAME AS Routine, r.ROUTINE_TYPE AS Tipo, r.LAST_ALTERED AS UltimaModifica, IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 0, 1) AS CorpoLeggibile, r.SQL_MODE AS Modo,
       CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) AS Impronta
  FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') ORDER BY r.ROUTINE_NAME;
SELECT (SELECT COUNT(DISTINCT pArticoliId) FROM articoli_distinta) AS DistinteEsistenti, (SELECT COUNT(*) FROM articoli_distinta) AS RigheEsistenti,
       (SELECT COUNT(*) FROM (SELECT articoliid FROM articoli_padcom GROUP BY articoliid HAVING COUNT(*) > 1) x) AS ArticoliConTestataDoppia,
       (SELECT COUNT(*) FROM articoli_distinta WHERE COALESCE(ArticoliId, 0) <= 0) AS RigheSenzaArticolo,
       @@global.log_bin AS LogBinario, @@session.sql_mode AS ModoDellaSessione;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261224_DISTINTA_BASE_DB_1A_forward.sql

```sql
-- GESTIONALE-DISTINTA-BASE-DB-1A (forward): quattro colonne in fondo a due tabelle, due indici, due viste. Nessuna istruzione USE, nessun DEFINER, nessuna routine.
-- Ripetibile: cio che e gia fatto non si rifa. Non cambia nessun dato esistente. Esito atteso: DISTINTA_BASE_DB_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- mette la sessione in SOLA LETTURA e poi si ferma: nessuna istruzione successiva puo scrivere, anche se lo strumento prosegue dopo l'errore.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi di Newarticoli_distinta e DelDistinta sono stati letti da taikun (copia del 23/12/2026): se il corpo
-- non e leggibile dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-24 00:00:00';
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
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Descrizione1', 'Abilitato', 'PrezzoAcquisto')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('id', 'articoliid', 'Tipo')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'DataOperazione')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoMedio', 'UltimoCosto', 'CostoValorizzazione', 'DataUltimoCosto', 'DataCalcolo')) OR (TABLE_NAME = 'articoli_listini' AND COLUMN_NAME IN ('id', 'ArticoliId', 'NListino', 'PrezzoAcquisto', 'Ricarico', 'PrezzoVendita', 'sconto1', 'sconto2', 'iva', 'Prezzo', 'PrezzoIvato', 'PrezzoRC')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'iva' AND COLUMN_NAME IN ('id', 'Valore'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('articoli', 'articoli_padcom', 'articoli_distinta', 'articoli_costi', 'articoli_listini', 'articoli_giacenze', 'iva') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta' AND COLUMN_TYPE = 'char(1)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_i1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j1 = IF(@ks_i1 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_i2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j2 = IF(@ks_i2 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe');
SET @ks_w1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe') = 'id,pArticoliId,ArticoliId,RigaDiCosto,Codice,Descrizione,Qnt,CostoUnitario,CostoRiga,Disponibile,Abilitato,HaDistinta,Note,DataOperazione,CodicePadre,DescrizionePadre', 1, 0);
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata');
SET @ks_w2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata') = 'id,Codice,Descrizione1,Abilitato,TipoDistinta,Righe,Costo,PrezzoListino1,PrezzoIvatoListino1,Margine,PuoiFarne,Giacenza,ComponentiDisattivati,ComponentiSenzaCosto,CostoSalvato,DataCalcoloCosto,DataOperazione', 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('DistintaBaseRicalcolaCosti|5727453e272ef82be8f895b614f1f688c312e0111b26cc6ed9d02c4f22339a2e|45816bcbe25aca48f1fb2543376fe9422d0e8321c505eae62e2d5d9ed78310b2', 'DistintaBaseSalva|8bf1f0b76c7079fcf315650ac11986e77133c288fe84ae1fb6a44189621e0fbd|cb420ece168c6a2618f01a799f096f47a9ab4c9a6dd09f247d85ceb82ab4c5f8', 'DistintaBaseElimina|e5811aca1de68dc515b8ae58fbad4ebf07e87c3adb15bc6e96b4f81750d7c682|e5f9a7db89073f6ad326b74c66b91d53920fc98297350cdcf3955a6b2a77dbdd', 'DistintaBasePrezzi|23e63eb52acd3610b5e46b8a4082ecaf3990c431ec01bbff97108195dd68c014|80ef53a1eec0b9a471cdf1af0083cd025a4f75b47cf3e58c08784b7e4a756b1d'));
SET @ks_op = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|daa37eeb40beb32a4f086d129d6c2ec031635beaa089524f7193a4cd5cbbd0cc', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|92f2251a2840cd61979e1ac4f29446e8f20d024b825f1ad10e352e62d01517cd') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|nascosto', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|nascosto'))));
SET @ks_rg = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|52906369dbb46ba6da063fc8c099ba4857c73645ed1155015f8fd9d8b587208d', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|9b8dc91af851bd8851299e262b38fcdc4e5138b6a20d94ecce86679d5b9e9224'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 38 AND @ks_eng = 7 AND (@ks_c1 = 0 OR @ks_g1 = 1) AND (@ks_c2 = 0 OR @ks_g2 = 1) AND (@ks_c3 = 0 OR @ks_g3 = 1) AND (@ks_c4 = 0 OR @ks_g4 = 1) AND (@ks_i1 = 0 OR @ks_j1 = 1) AND (@ks_i2 = 0 OR @ks_j2 = 1) AND (@ks_v1 = 0 OR @ks_w1 = 1) AND (@ks_v2 = 0 OR @ks_w2 = 1) AND @ks_op = 2 AND @ks_ro + @ks_rg = 2, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;

-- PASSO 1, colonne nuove (in fondo alla tabella: il programma di oggi non le vede)
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_c1 = 0, 'ALTER TABLE articoli_padcom ADD COLUMN TipoDistinta char(1) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'SELECT ''articoli_padcom.TipoDistinta: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_c2 = 0, 'ALTER TABLE articoli_distinta ADD COLUMN Descrizione varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'SELECT ''articoli_distinta.Descrizione: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_c3 = 0, 'ALTER TABLE articoli_distinta ADD COLUMN Costo decimal(15,5) NOT NULL DEFAULT 0.00000', 'SELECT ''articoli_distinta.Costo: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_c4 = 0, 'ALTER TABLE articoli_distinta ADD COLUMN Note varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'SELECT ''articoli_distinta.Note: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- PASSO 2, indici (non unici)
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_i1 = 0, 'ALTER TABLE articoli_padcom ADD INDEX idx_ArticoliId (articoliid)', 'SELECT ''articoli_padcom.idx_ArticoliId: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_i2 = 0, 'ALTER TABLE articoli_distinta ADD INDEX idx_ArticoliId (ArticoliId)', 'SELECT ''articoli_distinta.idx_ArticoliId: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- PASSO 3, viste (prima le righe, poi la testata che le legge)
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'CREATE OR REPLACE VIEW vdistintabaserighe AS SELECT d.id AS id, d.pArticoliId AS pArticoliId, COALESCE(d.ArticoliId, 0) AS ArticoliId, IF(COALESCE(d.ArticoliId, 0) = 0, 1, 0) AS RigaDiCosto, CONVERT(COALESCE(a.Codice, '''') USING utf8mb4) COLLATE utf8mb4_0900_ai_ci AS Codice, IF(COALESCE(d.ArticoliId, 0) = 0, COALESCE(d.Descrizione, ''''), CONVERT(COALESCE(a.Descrizione1, '''') USING utf8mb4) COLLATE utf8mb4_0900_ai_ci) AS Descrizione, CAST(COALESCE(d.Qnt, 0) AS DECIMAL(15,3)) AS Qnt, CAST(CASE WHEN COALESCE(d.ArticoliId, 0) = 0 THEN d.Costo WHEN c.CostoValorizzazione > 0 THEN c.CostoValorizzazione WHEN a.PrezzoAcquisto > 0 THEN a.PrezzoAcquisto ELSE 0 END AS DECIMAL(20,8)) AS CostoUnitario, CAST(CAST(COALESCE(d.Qnt, 0) AS DECIMAL(15,3)) * CAST(CASE WHEN COALESCE(d.ArticoliId, 0) = 0 THEN d.Costo WHEN c.CostoValorizzazione > 0 THEN c.CostoValorizzazione WHEN a.PrezzoAcquisto > 0 THEN a.PrezzoAcquisto ELSE 0 END AS DECIMAL(20,8)) AS DECIMAL(24,8)) AS CostoRiga, IF(COALESCE(d.ArticoliId, 0) = 0, NULL, GREATEST(COALESCE((SELECT SUM(CAST(g.Giacenza AS DECIMAL(15,3)) - CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(15,3))) FROM articoli_giacenze g WHERE g.MagazziniId = 1 AND g.ArticoliId = d.ArticoliId AND g.TCid = -1), 0), 0)) AS Disponibile, IF(COALESCE(d.ArticoliId, 0) = 0, 1, IF(a.Abilitato = 1, 1, 0)) AS Abilitato, IF(EXISTS (SELECT 1 FROM articoli_padcom p WHERE p.articoliid = d.ArticoliId AND d.ArticoliId > 0 AND p.TipoDistinta IS NOT NULL), 1, 0) AS HaDistinta, d.Note AS Note, d.DataOperazione AS DataOperazione, CONVERT(COALESCE(pa.Codice, '''') USING utf8mb4) COLLATE utf8mb4_0900_ai_ci AS CodicePadre, CONVERT(COALESCE(pa.Descrizione1, '''') USING utf8mb4) COLLATE utf8mb4_0900_ai_ci AS DescrizionePadre FROM articoli_distinta d LEFT JOIN articoli a ON a.id = d.ArticoliId AND d.ArticoliId > 0 LEFT JOIN articoli_costi c ON c.ArticoliId = d.ArticoliId AND d.ArticoliId > 0 LEFT JOIN articoli pa ON pa.id = d.pArticoliId', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'CREATE OR REPLACE VIEW vdistintabasetestata AS SELECT a.id AS id, CONVERT(COALESCE(a.Codice, '''') USING utf8mb4) COLLATE utf8mb4_0900_ai_ci AS Codice, CONVERT(COALESCE(a.Descrizione1, '''') USING utf8mb4) COLLATE utf8mb4_0900_ai_ci AS Descrizione1, IF(a.Abilitato = 1, 1, 0) AS Abilitato, t.TipoDistinta AS TipoDistinta, r.Righe AS Righe, CAST(r.Costo AS DECIMAL(24,8)) AS Costo, CAST(l.Prezzo AS DECIMAL(20,8)) AS PrezzoListino1, CAST(l.PrezzoIvato AS DECIMAL(20,8)) AS PrezzoIvatoListino1, IF(l.Prezzo > 0, CAST(ROUND((CAST(l.Prezzo AS DECIMAL(20,8)) - r.Costo) / CAST(l.Prezzo AS DECIMAL(20,8)) * 100, 2) AS DECIMAL(12,2)), NULL) AS Margine, IF(t.TipoDistinta = ''S'', NULL, r.PuoiFarne) AS PuoiFarne, (SELECT CAST(SUM(g.Giacenza) AS DECIMAL(15,3)) FROM articoli_giacenze g WHERE g.MagazziniId = 1 AND g.ArticoliId = a.id AND g.TCid = -1) AS Giacenza, r.ComponentiDisattivati AS ComponentiDisattivati, r.ComponentiSenzaCosto AS ComponentiSenzaCosto, CAST(c.CostoValorizzazione AS DECIMAL(15,5)) AS CostoSalvato, c.DataCalcolo AS DataCalcoloCosto, r.DataOperazione AS DataOperazione FROM articoli a JOIN (SELECT v.pArticoliId AS pArticoliId, COUNT(*) AS Righe, SUM(v.CostoRiga) AS Costo, MIN(IF(v.RigaDiCosto = 0 AND v.Qnt > 0, CAST(FLOOR(v.Disponibile / v.Qnt) AS SIGNED), NULL)) AS PuoiFarne, SUM(IF(v.RigaDiCosto = 0 AND v.Abilitato = 0, 1, 0)) AS ComponentiDisattivati, SUM(IF(v.RigaDiCosto = 0 AND v.CostoUnitario <= 0, 1, 0)) AS ComponentiSenzaCosto, MAX(v.DataOperazione) AS DataOperazione FROM vdistintabaserighe v GROUP BY v.pArticoliId) r ON r.pArticoliId = a.id LEFT JOIN (SELECT p.articoliid AS articoliid, MAX(p.TipoDistinta) AS TipoDistinta FROM articoli_padcom p WHERE p.TipoDistinta IS NOT NULL GROUP BY p.articoliid) t ON t.articoliid = a.id LEFT JOIN articoli_listini l ON l.ArticoliId = a.id AND l.NListino = 1 LEFT JOIN articoli_costi c ON c.ArticoliId = a.id', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- controllo finale
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Descrizione1', 'Abilitato', 'PrezzoAcquisto')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('id', 'articoliid', 'Tipo')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'DataOperazione')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoMedio', 'UltimoCosto', 'CostoValorizzazione', 'DataUltimoCosto', 'DataCalcolo')) OR (TABLE_NAME = 'articoli_listini' AND COLUMN_NAME IN ('id', 'ArticoliId', 'NListino', 'PrezzoAcquisto', 'Ricarico', 'PrezzoVendita', 'sconto1', 'sconto2', 'iva', 'Prezzo', 'PrezzoIvato', 'PrezzoRC')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'iva' AND COLUMN_NAME IN ('id', 'Valore'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('articoli', 'articoli_padcom', 'articoli_distinta', 'articoli_costi', 'articoli_listini', 'articoli_giacenze', 'iva') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta' AND COLUMN_TYPE = 'char(1)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_i1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j1 = IF(@ks_i1 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_i2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j2 = IF(@ks_i2 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe');
SET @ks_w1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe') = 'id,pArticoliId,ArticoliId,RigaDiCosto,Codice,Descrizione,Qnt,CostoUnitario,CostoRiga,Disponibile,Abilitato,HaDistinta,Note,DataOperazione,CodicePadre,DescrizionePadre', 1, 0);
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata');
SET @ks_w2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata') = 'id,Codice,Descrizione1,Abilitato,TipoDistinta,Righe,Costo,PrezzoListino1,PrezzoIvatoListino1,Margine,PuoiFarne,Giacenza,ComponentiDisattivati,ComponentiSenzaCosto,CostoSalvato,DataCalcoloCosto,DataOperazione', 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('DistintaBaseRicalcolaCosti|5727453e272ef82be8f895b614f1f688c312e0111b26cc6ed9d02c4f22339a2e|45816bcbe25aca48f1fb2543376fe9422d0e8321c505eae62e2d5d9ed78310b2', 'DistintaBaseSalva|8bf1f0b76c7079fcf315650ac11986e77133c288fe84ae1fb6a44189621e0fbd|cb420ece168c6a2618f01a799f096f47a9ab4c9a6dd09f247d85ceb82ab4c5f8', 'DistintaBaseElimina|e5811aca1de68dc515b8ae58fbad4ebf07e87c3adb15bc6e96b4f81750d7c682|e5f9a7db89073f6ad326b74c66b91d53920fc98297350cdcf3955a6b2a77dbdd', 'DistintaBasePrezzi|23e63eb52acd3610b5e46b8a4082ecaf3990c431ec01bbff97108195dd68c014|80ef53a1eec0b9a471cdf1af0083cd025a4f75b47cf3e58c08784b7e4a756b1d'));
SET @ks_op = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|daa37eeb40beb32a4f086d129d6c2ec031635beaa089524f7193a4cd5cbbd0cc', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|92f2251a2840cd61979e1ac4f29446e8f20d024b825f1ad10e352e62d01517cd') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|nascosto', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|nascosto'))));
SET @ks_rg = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|52906369dbb46ba6da063fc8c099ba4857c73645ed1155015f8fd9d8b587208d', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|9b8dc91af851bd8851299e262b38fcdc4e5138b6a20d94ecce86679d5b9e9224'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 38 AND @ks_eng = 7 AND (@ks_c1 = 0 OR @ks_g1 = 1) AND (@ks_c2 = 0 OR @ks_g2 = 1) AND (@ks_c3 = 0 OR @ks_g3 = 1) AND (@ks_c4 = 0 OR @ks_g4 = 1) AND (@ks_i1 = 0 OR @ks_j1 = 1) AND (@ks_i2 = 0 OR @ks_j2 = 1) AND (@ks_v1 = 0 OR @ks_w1 = 1) AND (@ks_v2 = 0 OR @ks_w2 = 1) AND @ks_op = 2 AND @ks_ro + @ks_rg = 2, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_g1 = 1 AND @ks_g2 = 1 AND @ks_g3 = 1 AND @ks_g4 = 1 AND @ks_j1 = 1 AND @ks_j2 = 1 AND @ks_w1 = 1 AND @ks_w2 = 1, 'DISTINTA_BASE_DB_FORWARD_OK', 'STOP: schema non completo') AS Esito,
       CONCAT(@ks_g1, @ks_g2, @ks_g3, @ks_g4) AS ColonneNuoveGiuste, CONCAT(@ks_j1, @ks_j2) AS IndiciGiusti, CONCAT(@ks_w1, @ks_w2) AS VisteGiuste;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261224_DISTINTA_BASE_DB_1A_routine.sql

```sql
-- GESTIONALE-DISTINTA-BASE-DB-1A (routine): quattro procedure nuove e il rifiuto nelle due routine vecchie della distinta.
-- Newarticoli_distinta e DelDistinta tengono nome, parametri e corpo: in testa hanno solo il rifiuto per le distinte salvate dal programma nuovo.
-- Nessuna istruzione USE, nessun DEFINER, nessuna funzione, nessun trigger. Da eseguire DOPO il forward. Ripetibile. Esito atteso: DISTINTA_BASE_DB_ROUTINE_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- mette la sessione in SOLA LETTURA e poi si ferma: MySQL rifiuta DROP e CREATE (errore 1792), che non possono passare da PREPARE.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi di Newarticoli_distinta e DelDistinta sono stati letti da taikun (copia del 23/12/2026): se il corpo
-- non e leggibile dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-24 00:00:00';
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
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Descrizione1', 'Abilitato', 'PrezzoAcquisto')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('id', 'articoliid', 'Tipo')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'DataOperazione')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoMedio', 'UltimoCosto', 'CostoValorizzazione', 'DataUltimoCosto', 'DataCalcolo')) OR (TABLE_NAME = 'articoli_listini' AND COLUMN_NAME IN ('id', 'ArticoliId', 'NListino', 'PrezzoAcquisto', 'Ricarico', 'PrezzoVendita', 'sconto1', 'sconto2', 'iva', 'Prezzo', 'PrezzoIvato', 'PrezzoRC')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'iva' AND COLUMN_NAME IN ('id', 'Valore'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('articoli', 'articoli_padcom', 'articoli_distinta', 'articoli_costi', 'articoli_listini', 'articoli_giacenze', 'iva') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta' AND COLUMN_TYPE = 'char(1)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_i1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j1 = IF(@ks_i1 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_i2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j2 = IF(@ks_i2 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe');
SET @ks_w1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe') = 'id,pArticoliId,ArticoliId,RigaDiCosto,Codice,Descrizione,Qnt,CostoUnitario,CostoRiga,Disponibile,Abilitato,HaDistinta,Note,DataOperazione,CodicePadre,DescrizionePadre', 1, 0);
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata');
SET @ks_w2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata') = 'id,Codice,Descrizione1,Abilitato,TipoDistinta,Righe,Costo,PrezzoListino1,PrezzoIvatoListino1,Margine,PuoiFarne,Giacenza,ComponentiDisattivati,ComponentiSenzaCosto,CostoSalvato,DataCalcoloCosto,DataOperazione', 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('DistintaBaseRicalcolaCosti|5727453e272ef82be8f895b614f1f688c312e0111b26cc6ed9d02c4f22339a2e|45816bcbe25aca48f1fb2543376fe9422d0e8321c505eae62e2d5d9ed78310b2', 'DistintaBaseSalva|8bf1f0b76c7079fcf315650ac11986e77133c288fe84ae1fb6a44189621e0fbd|cb420ece168c6a2618f01a799f096f47a9ab4c9a6dd09f247d85ceb82ab4c5f8', 'DistintaBaseElimina|e5811aca1de68dc515b8ae58fbad4ebf07e87c3adb15bc6e96b4f81750d7c682|e5f9a7db89073f6ad326b74c66b91d53920fc98297350cdcf3955a6b2a77dbdd', 'DistintaBasePrezzi|23e63eb52acd3610b5e46b8a4082ecaf3990c431ec01bbff97108195dd68c014|80ef53a1eec0b9a471cdf1af0083cd025a4f75b47cf3e58c08784b7e4a756b1d'));
SET @ks_op = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|daa37eeb40beb32a4f086d129d6c2ec031635beaa089524f7193a4cd5cbbd0cc', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|92f2251a2840cd61979e1ac4f29446e8f20d024b825f1ad10e352e62d01517cd') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|nascosto', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|nascosto'))));
SET @ks_rg = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|52906369dbb46ba6da063fc8c099ba4857c73645ed1155015f8fd9d8b587208d', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|9b8dc91af851bd8851299e262b38fcdc4e5138b6a20d94ecce86679d5b9e9224'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 38 AND @ks_eng = 7 AND (@ks_c1 = 0 OR @ks_g1 = 1) AND (@ks_c2 = 0 OR @ks_g2 = 1) AND (@ks_c3 = 0 OR @ks_g3 = 1) AND (@ks_c4 = 0 OR @ks_g4 = 1) AND (@ks_i1 = 0 OR @ks_j1 = 1) AND (@ks_i2 = 0 OR @ks_j2 = 1) AND (@ks_v1 = 0 OR @ks_w1 = 1) AND (@ks_v2 = 0 OR @ks_w2 = 1) AND @ks_op = 2 AND @ks_ro + @ks_rg = 2, 1, 0);
SET @ks_pre = IF(@ks_pre = 1 AND @ks_g1 = 1 AND @ks_g2 = 1 AND @ks_g3 = 1 AND @ks_g4 = 1 AND @ks_j1 = 1 AND @ks_j2 = 1 AND @ks_w1 = 1 AND @ks_w2 = 1, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@session.sql_mode;
SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';

DROP PROCEDURE IF EXISTS DistintaBaseRicalcolaCosti;
DELIMITER $$
CREATE PROCEDURE DistintaBaseRicalcolaCosti()
BEGIN
  DECLARE vBlocco VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64);
  DECLARE vPreso INT DEFAULT 0;
  DECLARE vGiro INT DEFAULT 0;
  DECLARE vCambiate INT DEFAULT 1;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    IF vPreso = 1 THEN
      DO RELEASE_LOCK(vBlocco);
    END IF;
    RESIGNAL;
  END;
  IF COALESCE(GET_LOCK(vBlocco, 10), 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_OCCUPATA_RIPROVARE';
  END IF;
  SET vPreso = 1;
  WHILE vGiro < 6 AND vCambiate > 0 DO
    INSERT INTO articoli_costi (ArticoliId, CostoMedio, UltimoCosto, CostoValorizzazione, DataUltimoCosto, DataCalcolo)
    SELECT t.id, t.Costo, t.Costo, t.Costo, NULL, CURDATE()
    FROM (SELECT v.pArticoliId AS id, CAST(LEAST(ROUND(SUM(v.CostoRiga), 5), 9999999999.99999) AS DECIMAL(15,5)) AS Costo
          FROM vdistintabaserighe v
          WHERE EXISTS (SELECT 1 FROM articoli_padcom p WHERE p.articoliid = v.pArticoliId AND p.TipoDistinta IS NOT NULL)
            AND EXISTS (SELECT 1 FROM articoli a WHERE a.id = v.pArticoliId)
          GROUP BY v.pArticoliId) t
    ON DUPLICATE KEY UPDATE CostoMedio = t.Costo, UltimoCosto = t.Costo, CostoValorizzazione = t.Costo, DataUltimoCosto = NULL, DataCalcolo = CURDATE();
    SET vCambiate = ROW_COUNT();
    SET vGiro = vGiro + 1;
  END WHILE;
  DO RELEASE_LOCK(vBlocco);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS DistintaBaseSalva;
DELIMITER $$
CREATE PROCEDURE DistintaBaseSalva(IN parArticoliId int, IN parTipoDistinta char(1) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parRighe text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, OUT parRetVal int)
BEGIN
  DECLARE vBlocco VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64);
  DECLARE vPreso INT DEFAULT 0;
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vTipo CHAR(1) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
  DECLARE vN INT DEFAULT 0;
  DECLARE vI INT DEFAULT 0;
  DECLARE vE1 INT DEFAULT 0;
  DECLARE vE2 INT DEFAULT 0;
  DECLARE vE3 INT DEFAULT 0;
  DECLARE vE4 INT DEFAULT 0;
  DECLARE vE5 INT DEFAULT 0;
  DECLARE vE6 INT DEFAULT 0;
  DECLARE vE7 INT DEFAULT 0;
  DECLARE vCiclo INT DEFAULT 0;
  DECLARE vSotto INT DEFAULT 0;
  DECLARE vSopra INT DEFAULT 0;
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
  IF parArticoliId IS NULL OR parArticoliId <= 0 OR NOT EXISTS (SELECT 1 FROM articoli WHERE id = parArticoliId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_ARTICOLO_INESISTENTE';
  END IF;
  SET vTipo = CASE WHEN parTipoDistinta = 'K' THEN 'K' WHEN parTipoDistinta = 'A' THEN 'A' WHEN parTipoDistinta = 'S' THEN 'S' ELSE NULL END;
  IF vTipo IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_TIPO_NON_VALIDO';
  END IF;
  IF parRighe IS NULL OR COALESCE(JSON_VALID(parRighe), 0) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_RIGHE_NON_VALIDE';
  END IF;
  IF JSON_TYPE(CAST(parRighe AS JSON)) <> 'ARRAY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_RIGHE_NON_VALIDE';
  END IF;
  SET vN = JSON_LENGTH(CAST(parRighe AS JSON));
  IF vN = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_SENZA_RIGHE';
  END IF;
  IF vN > 200 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_TROPPE_RIGHE';
  END IF;
  BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_RIGHE_NON_VALIDE';
    SELECT COALESCE(SUM(IF(j.ArticoliId IS NULL OR j.ArticoliId < 0 OR j.ArticoliId > 2147483647 OR j.ArticoliId <> FLOOR(j.ArticoliId), 1, 0)), 0),
           COALESCE(SUM(IF(j.Qnt IS NULL OR j.Qnt <= 0 OR j.Qnt > 999999999 OR j.Qnt <> ROUND(j.Qnt, 3), 1, 0)), 0),
           COALESCE(SUM(IF(j.ArticoliId = 0 AND (CHAR_LENGTH(TRIM(COALESCE(j.Descrizione, ''))) = 0 OR j.Costo IS NULL OR j.Costo < 0 OR j.Costo > 999999999 OR j.Costo <> ROUND(j.Costo, 5)), 1, 0)), 0),
           COALESCE(SUM(IF(CHAR_LENGTH(TRIM(COALESCE(j.Descrizione, ''))) > 100 OR CHAR_LENGTH(TRIM(COALESCE(j.Note, ''))) > 200, 1, 0)), 0),
           COALESCE(SUM(IF(j.ArticoliId = parArticoliId, 1, 0)), 0),
           COALESCE(SUM(IF(j.ArticoliId > 0 AND NOT EXISTS (SELECT 1 FROM articoli a WHERE a.id = j.ArticoliId), 1, 0)), 0),
           COUNT(IF(j.ArticoliId > 0, 1, NULL)) - COUNT(DISTINCT IF(j.ArticoliId > 0, j.ArticoliId, NULL))
      INTO vE1, vE2, vE3, vE4, vE5, vE6, vE7
      FROM JSON_TABLE(parRighe, '$[*]' COLUMNS (Pos FOR ORDINALITY, ArticoliId DECIMAL(30,10) PATH '$.ArticoliId' NULL ON EMPTY ERROR ON ERROR, Qnt DECIMAL(30,10) PATH '$.Qnt' NULL ON EMPTY ERROR ON ERROR, Costo DECIMAL(30,10) PATH '$.Costo' NULL ON EMPTY ERROR ON ERROR, Descrizione VARCHAR(1000) PATH '$.Descrizione' NULL ON EMPTY ERROR ON ERROR, Note VARCHAR(1000) PATH '$.Note' NULL ON EMPTY ERROR ON ERROR)) j;
  END;
  IF vE1 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_COMPONENTE_NON_VALIDO';
  END IF;
  IF vE2 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_QUANTITA_NON_VALIDA';
  END IF;
  IF vE3 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_RIGA_DI_COSTO_NON_VALIDA';
  END IF;
  IF vE4 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_TESTO_TROPPO_LUNGO';
  END IF;
  IF vE5 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_COMPONENTE_UGUALE_AL_PADRE';
  END IF;
  IF vE6 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_COMPONENTE_INESISTENTE';
  END IF;
  IF vE7 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_COMPONENTE_RIPETUTO';
  END IF;
  IF COALESCE(GET_LOCK(vBlocco, 10), 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_OCCUPATA_RIPROVARE';
  END IF;
  SET vPreso = 1;
  WITH RECURSIVE giu (id, liv) AS (
    SELECT DISTINCT CAST(j.ArticoliId AS SIGNED), 1 FROM JSON_TABLE(parRighe, '$[*]' COLUMNS (Pos FOR ORDINALITY, ArticoliId DECIMAL(30,10) PATH '$.ArticoliId' NULL ON EMPTY ERROR ON ERROR, Qnt DECIMAL(30,10) PATH '$.Qnt' NULL ON EMPTY ERROR ON ERROR, Costo DECIMAL(30,10) PATH '$.Costo' NULL ON EMPTY ERROR ON ERROR, Descrizione VARCHAR(1000) PATH '$.Descrizione' NULL ON EMPTY ERROR ON ERROR, Note VARCHAR(1000) PATH '$.Note' NULL ON EMPTY ERROR ON ERROR)) j WHERE j.ArticoliId > 0
    UNION
    SELECT CAST(d.ArticoliId AS SIGNED), g.liv + 1 FROM giu g JOIN articoli_distinta d ON d.pArticoliId = g.id WHERE d.ArticoliId > 0 AND g.liv < 7
  )
  SELECT COALESCE(SUM(IF(g.id = parArticoliId, 1, 0)), 0),
         COALESCE(MAX(IF(g.id <> parArticoliId AND EXISTS (SELECT 1 FROM articoli_distinta x WHERE x.pArticoliId = g.id), g.liv, 0)), 0)
    INTO vCiclo, vSotto FROM giu g;
  IF vCiclo > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_CICLO';
  END IF;
  WITH RECURSIVE su (id, liv) AS (
    SELECT DISTINCT CAST(d.pArticoliId AS SIGNED), 1 FROM articoli_distinta d WHERE d.ArticoliId = parArticoliId AND d.pArticoliId > 0
    UNION
    SELECT CAST(d.pArticoliId AS SIGNED), s.liv + 1 FROM su s JOIN articoli_distinta d ON d.ArticoliId = s.id WHERE d.pArticoliId > 0 AND s.liv < 7
  )
  SELECT COALESCE(MAX(s.liv), 0) INTO vSopra FROM su s;
  IF vSopra + 1 + vSotto > 5 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_TROPPI_LIVELLI';
  END IF;
  START TRANSACTION;
  SET vTrn = 1;
  DELETE FROM articoli_distinta WHERE pArticoliId = parArticoliId;
  WHILE vI < vN DO
    INSERT INTO articoli_distinta (pArticoliId, ArticoliId, Qnt, Descrizione, Costo, Note)
    SELECT parArticoliId, CAST(j.ArticoliId AS SIGNED), CAST(j.Qnt AS DECIMAL(15,3)), IF(j.ArticoliId = 0, TRIM(j.Descrizione), NULL),
           IF(j.ArticoliId = 0, CAST(j.Costo AS DECIMAL(15,5)), 0), NULLIF(TRIM(COALESCE(j.Note, '')), '')
      FROM JSON_TABLE(parRighe, '$[*]' COLUMNS (Pos FOR ORDINALITY, ArticoliId DECIMAL(30,10) PATH '$.ArticoliId' NULL ON EMPTY ERROR ON ERROR, Qnt DECIMAL(30,10) PATH '$.Qnt' NULL ON EMPTY ERROR ON ERROR, Costo DECIMAL(30,10) PATH '$.Costo' NULL ON EMPTY ERROR ON ERROR, Descrizione VARCHAR(1000) PATH '$.Descrizione' NULL ON EMPTY ERROR ON ERROR, Note VARCHAR(1000) PATH '$.Note' NULL ON EMPTY ERROR ON ERROR)) j WHERE j.Pos = vI + 1;
    SET vI = vI + 1;
  END WHILE;
  UPDATE articoli_padcom SET TipoDistinta = vTipo, Tipo = 'C' WHERE articoliid = parArticoliId;
  IF NOT EXISTS (SELECT 1 FROM articoli_padcom WHERE articoliid = parArticoliId) THEN
    INSERT INTO articoli_padcom (articoliid, Tipo, TipoDistinta) VALUES (parArticoliId, 'C', vTipo);
  END IF;
  CALL DistintaBaseRicalcolaCosti();
  COMMIT;
  SET vTrn = 0;
  DO RELEASE_LOCK(vBlocco);
  SET vPreso = 0;
  SET parRetVal = vN;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS DistintaBaseElimina;
DELIMITER $$
CREATE PROCEDURE DistintaBaseElimina(IN parArticoliId int, OUT parRetVal int)
BEGIN
  DECLARE vBlocco VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64);
  DECLARE vPreso INT DEFAULT 0;
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vRighe INT DEFAULT 0;
  DECLARE vNuova INT DEFAULT 0;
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
  IF parArticoliId IS NULL OR parArticoliId <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_ARTICOLO_INESISTENTE';
  END IF;
  IF COALESCE(GET_LOCK(vBlocco, 10), 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_OCCUPATA_RIPROVARE';
  END IF;
  SET vPreso = 1;
  SELECT COUNT(*) INTO vRighe FROM articoli_distinta WHERE pArticoliId = parArticoliId;
  SELECT COUNT(*) INTO vNuova FROM articoli_padcom WHERE articoliid = parArticoliId AND TipoDistinta IS NOT NULL;
  IF vRighe = 0 AND vNuova = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_INESISTENTE';
  END IF;
  START TRANSACTION;
  SET vTrn = 1;
  DELETE FROM articoli_distinta WHERE pArticoliId = parArticoliId;
  UPDATE articoli_padcom SET TipoDistinta = NULL, Tipo = 'C' WHERE articoliid = parArticoliId;
  IF vNuova > 0 THEN
    DELETE FROM articoli_costi WHERE ArticoliId = parArticoliId AND DataUltimoCosto IS NULL;
  END IF;
  CALL DistintaBaseRicalcolaCosti();
  COMMIT;
  SET vTrn = 0;
  DO RELEASE_LOCK(vBlocco);
  SET vPreso = 0;
  SET parRetVal = vRighe;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS DistintaBasePrezzi;
DELIMITER $$
CREATE PROCEDURE DistintaBasePrezzi(IN parArticoliId int, IN parMetodo char(1) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parScontoKit decimal(5,2), IN parListini text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parScrivi tinyint)
BEGIN
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vMetodo CHAR(1) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
  DECLARE vSconto DECIMAL(7,2) DEFAULT 0;
  DECLARE vScrivi INT DEFAULT 0;
  DECLARE vCosto DECIMAL(24,8) DEFAULT 0;
  DECLARE vN INT DEFAULT 0;
  DECLARE vE1 INT DEFAULT 0;
  DECLARE vE2 INT DEFAULT 0;
  DECLARE vE3 INT DEFAULT 0;
  DECLARE vE4 INT DEFAULT 0;
  DECLARE vE5 INT DEFAULT 0;
  DECLARE vE6 INT DEFAULT 0;
  DECLARE vE7 INT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    IF vTrn = 1 THEN
      ROLLBACK;
    END IF;
    RESIGNAL;
  END;
  SET vMetodo = CASE WHEN parMetodo = 'R' THEN 'R' WHEN parMetodo = 'S' THEN 'S' WHEN parMetodo = 'M' THEN 'M' ELSE NULL END;
  IF vMetodo IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_METODO_NON_VALIDO';
  END IF;
  SET vSconto = COALESCE(parScontoKit, 0);
  IF vSconto < 0 OR vSconto >= 100 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_SCONTO_NON_VALIDO';
  END IF;
  SET vScrivi = IF(COALESCE(parScrivi, 0) = 1, 1, 0);
  IF parArticoliId IS NULL OR NOT EXISTS (SELECT 1 FROM articoli_padcom WHERE articoliid = parArticoliId AND TipoDistinta IS NOT NULL) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_INESISTENTE';
  END IF;
  IF parListini IS NULL OR COALESCE(JSON_VALID(parListini), 0) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_LISTINI_NON_VALIDI';
  END IF;
  IF JSON_TYPE(CAST(parListini AS JSON)) <> 'ARRAY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_LISTINI_NON_VALIDI';
  END IF;
  SET vN = JSON_LENGTH(CAST(parListini AS JSON));
  IF vN > 100 OR (vScrivi = 1 AND vN = 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_LISTINI_NON_VALIDI';
  END IF;
  BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_LISTINI_NON_VALIDI';
    SELECT COALESCE(SUM(IF(j.NListino IS NULL OR j.NListino < 1 OR j.NListino > 9999 OR j.NListino <> FLOOR(j.NListino), 1, 0)), 0),
           COUNT(*) - COUNT(DISTINCT j.NListino),
           COALESCE(SUM(IF((vMetodo = 'R' AND (j.Valore IS NULL OR j.Valore <= -100 OR j.Valore > 100000))
                        OR (vMetodo = 'M' AND (j.Valore IS NULL OR j.Valore < 0 OR j.Valore > 9999999 OR j.Valore <> ROUND(j.Valore, 8))), 1, 0)), 0),
           COALESCE(SUM(IF(NOT EXISTS (SELECT 1 FROM articoli_listini l WHERE l.ArticoliId = parArticoliId AND l.NListino = j.NListino), 1, 0)), 0),
           COALESCE(SUM(IF(vMetodo = 'S' AND EXISTS (SELECT 1 FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId AND d.ArticoliId > 0
                        AND NOT EXISTS (SELECT 1 FROM articoli_listini lc WHERE lc.ArticoliId = d.ArticoliId AND lc.NListino = j.NListino)), 1, 0)), 0)
      INTO vE1, vE2, vE3, vE4, vE5
      FROM (SELECT jj.NListino AS NListino, jj.Valore AS Valore FROM JSON_TABLE(parListini, '$[*]' COLUMNS (NListino DECIMAL(30,10) PATH '$.NListino' NULL ON EMPTY ERROR ON ERROR, Valore DECIMAL(30,10) PATH '$.Valore' NULL ON EMPTY ERROR ON ERROR)) jj) j;
  END;
  IF vE1 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_LISTINO_NON_VALIDO';
  END IF;
  IF vE2 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_LISTINO_RIPETUTO';
  END IF;
  IF vE3 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_VALORE_NON_VALIDO';
  END IF;
  IF vE4 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_LISTINO_MANCANTE';
  END IF;
  IF vE5 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_COMPONENTE_SENZA_LISTINO';
  END IF;
  SELECT CAST(COALESCE(SUM(v.CostoRiga), 0) AS DECIMAL(24,8)) INTO vCosto FROM vdistintabaserighe v WHERE v.pArticoliId = parArticoliId;
  IF vCosto > 9999999 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_PREZZO_FUORI_MISURA';
  END IF;
  SELECT COALESCE(SUM(IF(n.Selezionato = 1 AND n.IvaValore IS NULL, 1, 0)), 0),
         COALESCE(SUM(IF(n.Selezionato = 1 AND (n.PrezzoVenditaNuovo IS NULL OR n.PrezzoNuovo IS NULL OR n.PrezzoVenditaNuovo < 0 OR n.PrezzoNuovo < 0
                     OR n.PrezzoVenditaNuovo > 9999999 OR n.PrezzoIvatoNuovo > 9999999 OR ABS(n.RicaricoNuovo) > 9999999), 1, 0)), 0)
    INTO vE6, vE7
    FROM (
      SELECT b.id AS id, b.NListino AS NListino, b.Selezionato AS Selezionato, b.PrezzoVenditaAttuale AS PrezzoVenditaAttuale, b.PrezzoAttuale AS PrezzoAttuale,
             b.PrezzoIvatoAttuale AS PrezzoIvatoAttuale, b.PV AS PrezzoVenditaNuovo, IF(b.Selezionato = 1, b.S1, NULL) AS Sconto1Nuovo, IF(b.Selezionato = 1, b.S2, NULL) AS Sconto2Nuovo,
             b.P AS PrezzoNuovo, CAST(b.P - b.PrezzoAttuale AS DECIMAL(20,8)) AS Differenza,
             CAST(ROUND(b.P * (1 + b.IvaValore / 100), 8) AS DECIMAL(20,8)) AS PrezzoIvatoNuovo,
             IF(b.PV IS NULL, NULL, IF(vCosto > 0, CAST(ROUND((b.PV - vCosto) / vCosto * 100, 8) AS DECIMAL(24,8)), CAST(0 AS DECIMAL(24,8)))) AS RicaricoNuovo,
             IF(b.P IS NULL OR b.P <= 0, NULL, CAST(ROUND((b.P - vCosto) / b.P * 100, 2) AS DECIMAL(12,2))) AS MargineNuovo,
             vCosto AS Costo, b.IvaValore AS IvaValore
        FROM (SELECT a.*, CAST(ROUND(a.PV * (1 - a.S1 / 100) * (1 - a.S2 / 100), 8) AS DECIMAL(20,8)) AS P
                FROM (SELECT l.id AS id, l.NListino AS NListino, IF(j.NListino IS NULL, 0, 1) AS Selezionato,
                             CAST(COALESCE(l.PrezzoVendita, 0) AS DECIMAL(20,8)) AS PrezzoVenditaAttuale, CAST(COALESCE(l.Prezzo, 0) AS DECIMAL(20,8)) AS PrezzoAttuale,
                             CAST(COALESCE(l.PrezzoIvato, 0) AS DECIMAL(20,8)) AS PrezzoIvatoAttuale, CAST(i.Valore AS DECIMAL(10,3)) AS IvaValore,
                             IF(j.NListino IS NULL, NULL, CAST(ROUND(CASE vMetodo WHEN 'R' THEN vCosto * (1 + j.Valore / 100)
                                  WHEN 'S' THEN (SELECT COALESCE(SUM(CAST(COALESCE(d.Qnt, 0) AS DECIMAL(15,3)) * IF(COALESCE(d.ArticoliId, 0) = 0, d.Costo, COALESCE((SELECT CAST(lc.Prezzo AS DECIMAL(20,8)) FROM articoli_listini lc WHERE lc.ArticoliId = d.ArticoliId AND lc.NListino = l.NListino), 0))), 0) FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId) * (1 - vSconto / 100) ELSE j.Valore END, 8) AS DECIMAL(20,8))) AS PV,
                             IF(vMetodo = 'R', CAST(COALESCE(l.sconto1, 0) AS DECIMAL(14,8)), CAST(0 AS DECIMAL(14,8))) AS S1, IF(vMetodo = 'R', CAST(COALESCE(l.sconto2, 0) AS DECIMAL(14,8)), CAST(0 AS DECIMAL(14,8))) AS S2
                        FROM articoli_listini l LEFT JOIN (SELECT jj.NListino AS NListino, jj.Valore AS Valore FROM JSON_TABLE(parListini, '$[*]' COLUMNS (NListino DECIMAL(30,10) PATH '$.NListino' NULL ON EMPTY ERROR ON ERROR, Valore DECIMAL(30,10) PATH '$.Valore' NULL ON EMPTY ERROR ON ERROR)) jj) j ON j.NListino = l.NListino LEFT JOIN iva i ON i.id = l.iva
                       WHERE l.ArticoliId = parArticoliId) a) b
    ) n;
  IF vE6 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_IVA_MANCANTE';
  END IF;
  IF vE7 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_PREZZO_FUORI_MISURA';
  END IF;
  IF vScrivi = 1 THEN
    START TRANSACTION;
    SET vTrn = 1;
  END IF;
  SELECT n.NListino, n.Selezionato, n.PrezzoVenditaAttuale, n.PrezzoAttuale, n.PrezzoIvatoAttuale, n.PrezzoVenditaNuovo, n.Sconto1Nuovo, n.Sconto2Nuovo,
         n.PrezzoNuovo, IF(n.Selezionato = 1, n.Differenza, NULL) AS Differenza, IF(n.Selezionato = 1, n.PrezzoIvatoNuovo, NULL) AS PrezzoIvatoNuovo,
         n.RicaricoNuovo, IF(n.Selezionato = 1, n.MargineNuovo, NULL) AS MargineNuovo, n.Costo, n.IvaValore, IF(vScrivi = 1 AND n.Selezionato = 1, 1, 0) AS Scritto
    FROM (
      SELECT b.id AS id, b.NListino AS NListino, b.Selezionato AS Selezionato, b.PrezzoVenditaAttuale AS PrezzoVenditaAttuale, b.PrezzoAttuale AS PrezzoAttuale,
             b.PrezzoIvatoAttuale AS PrezzoIvatoAttuale, b.PV AS PrezzoVenditaNuovo, IF(b.Selezionato = 1, b.S1, NULL) AS Sconto1Nuovo, IF(b.Selezionato = 1, b.S2, NULL) AS Sconto2Nuovo,
             b.P AS PrezzoNuovo, CAST(b.P - b.PrezzoAttuale AS DECIMAL(20,8)) AS Differenza,
             CAST(ROUND(b.P * (1 + b.IvaValore / 100), 8) AS DECIMAL(20,8)) AS PrezzoIvatoNuovo,
             IF(b.PV IS NULL, NULL, IF(vCosto > 0, CAST(ROUND((b.PV - vCosto) / vCosto * 100, 8) AS DECIMAL(24,8)), CAST(0 AS DECIMAL(24,8)))) AS RicaricoNuovo,
             IF(b.P IS NULL OR b.P <= 0, NULL, CAST(ROUND((b.P - vCosto) / b.P * 100, 2) AS DECIMAL(12,2))) AS MargineNuovo,
             vCosto AS Costo, b.IvaValore AS IvaValore
        FROM (SELECT a.*, CAST(ROUND(a.PV * (1 - a.S1 / 100) * (1 - a.S2 / 100), 8) AS DECIMAL(20,8)) AS P
                FROM (SELECT l.id AS id, l.NListino AS NListino, IF(j.NListino IS NULL, 0, 1) AS Selezionato,
                             CAST(COALESCE(l.PrezzoVendita, 0) AS DECIMAL(20,8)) AS PrezzoVenditaAttuale, CAST(COALESCE(l.Prezzo, 0) AS DECIMAL(20,8)) AS PrezzoAttuale,
                             CAST(COALESCE(l.PrezzoIvato, 0) AS DECIMAL(20,8)) AS PrezzoIvatoAttuale, CAST(i.Valore AS DECIMAL(10,3)) AS IvaValore,
                             IF(j.NListino IS NULL, NULL, CAST(ROUND(CASE vMetodo WHEN 'R' THEN vCosto * (1 + j.Valore / 100)
                                  WHEN 'S' THEN (SELECT COALESCE(SUM(CAST(COALESCE(d.Qnt, 0) AS DECIMAL(15,3)) * IF(COALESCE(d.ArticoliId, 0) = 0, d.Costo, COALESCE((SELECT CAST(lc.Prezzo AS DECIMAL(20,8)) FROM articoli_listini lc WHERE lc.ArticoliId = d.ArticoliId AND lc.NListino = l.NListino), 0))), 0) FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId) * (1 - vSconto / 100) ELSE j.Valore END, 8) AS DECIMAL(20,8))) AS PV,
                             IF(vMetodo = 'R', CAST(COALESCE(l.sconto1, 0) AS DECIMAL(14,8)), CAST(0 AS DECIMAL(14,8))) AS S1, IF(vMetodo = 'R', CAST(COALESCE(l.sconto2, 0) AS DECIMAL(14,8)), CAST(0 AS DECIMAL(14,8))) AS S2
                        FROM articoli_listini l LEFT JOIN (SELECT jj.NListino AS NListino, jj.Valore AS Valore FROM JSON_TABLE(parListini, '$[*]' COLUMNS (NListino DECIMAL(30,10) PATH '$.NListino' NULL ON EMPTY ERROR ON ERROR, Valore DECIMAL(30,10) PATH '$.Valore' NULL ON EMPTY ERROR ON ERROR)) jj) j ON j.NListino = l.NListino LEFT JOIN iva i ON i.id = l.iva
                       WHERE l.ArticoliId = parArticoliId) a) b
    ) n ORDER BY n.NListino;
  IF vScrivi = 1 THEN
    UPDATE articoli_listini l JOIN (
      SELECT b.id AS id, b.NListino AS NListino, b.Selezionato AS Selezionato, b.PrezzoVenditaAttuale AS PrezzoVenditaAttuale, b.PrezzoAttuale AS PrezzoAttuale,
             b.PrezzoIvatoAttuale AS PrezzoIvatoAttuale, b.PV AS PrezzoVenditaNuovo, IF(b.Selezionato = 1, b.S1, NULL) AS Sconto1Nuovo, IF(b.Selezionato = 1, b.S2, NULL) AS Sconto2Nuovo,
             b.P AS PrezzoNuovo, CAST(b.P - b.PrezzoAttuale AS DECIMAL(20,8)) AS Differenza,
             CAST(ROUND(b.P * (1 + b.IvaValore / 100), 8) AS DECIMAL(20,8)) AS PrezzoIvatoNuovo,
             IF(b.PV IS NULL, NULL, IF(vCosto > 0, CAST(ROUND((b.PV - vCosto) / vCosto * 100, 8) AS DECIMAL(24,8)), CAST(0 AS DECIMAL(24,8)))) AS RicaricoNuovo,
             IF(b.P IS NULL OR b.P <= 0, NULL, CAST(ROUND((b.P - vCosto) / b.P * 100, 2) AS DECIMAL(12,2))) AS MargineNuovo,
             vCosto AS Costo, b.IvaValore AS IvaValore
        FROM (SELECT a.*, CAST(ROUND(a.PV * (1 - a.S1 / 100) * (1 - a.S2 / 100), 8) AS DECIMAL(20,8)) AS P
                FROM (SELECT l.id AS id, l.NListino AS NListino, IF(j.NListino IS NULL, 0, 1) AS Selezionato,
                             CAST(COALESCE(l.PrezzoVendita, 0) AS DECIMAL(20,8)) AS PrezzoVenditaAttuale, CAST(COALESCE(l.Prezzo, 0) AS DECIMAL(20,8)) AS PrezzoAttuale,
                             CAST(COALESCE(l.PrezzoIvato, 0) AS DECIMAL(20,8)) AS PrezzoIvatoAttuale, CAST(i.Valore AS DECIMAL(10,3)) AS IvaValore,
                             IF(j.NListino IS NULL, NULL, CAST(ROUND(CASE vMetodo WHEN 'R' THEN vCosto * (1 + j.Valore / 100)
                                  WHEN 'S' THEN (SELECT COALESCE(SUM(CAST(COALESCE(d.Qnt, 0) AS DECIMAL(15,3)) * IF(COALESCE(d.ArticoliId, 0) = 0, d.Costo, COALESCE((SELECT CAST(lc.Prezzo AS DECIMAL(20,8)) FROM articoli_listini lc WHERE lc.ArticoliId = d.ArticoliId AND lc.NListino = l.NListino), 0))), 0) FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId) * (1 - vSconto / 100) ELSE j.Valore END, 8) AS DECIMAL(20,8))) AS PV,
                             IF(vMetodo = 'R', CAST(COALESCE(l.sconto1, 0) AS DECIMAL(14,8)), CAST(0 AS DECIMAL(14,8))) AS S1, IF(vMetodo = 'R', CAST(COALESCE(l.sconto2, 0) AS DECIMAL(14,8)), CAST(0 AS DECIMAL(14,8))) AS S2
                        FROM articoli_listini l LEFT JOIN (SELECT jj.NListino AS NListino, jj.Valore AS Valore FROM JSON_TABLE(parListini, '$[*]' COLUMNS (NListino DECIMAL(30,10) PATH '$.NListino' NULL ON EMPTY ERROR ON ERROR, Valore DECIMAL(30,10) PATH '$.Valore' NULL ON EMPTY ERROR ON ERROR)) jj) j ON j.NListino = l.NListino LEFT JOIN iva i ON i.id = l.iva
                       WHERE l.ArticoliId = parArticoliId) a) b
      LIMIT 1000000
    ) n ON n.id = l.id
       SET l.PrezzoAcquisto = vCosto, l.Ricarico = n.RicaricoNuovo, l.PrezzoVendita = n.PrezzoVenditaNuovo, l.sconto1 = n.Sconto1Nuovo, l.sconto2 = n.Sconto2Nuovo,
           l.Prezzo = n.PrezzoNuovo, l.PrezzoIvato = n.PrezzoIvatoNuovo, l.PrezzoRC = n.PrezzoIvatoNuovo
     WHERE n.Selezionato = 1;
    COMMIT;
    SET vTrn = 0;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS Newarticoli_distinta;
DELIMITER $$
CREATE PROCEDURE Newarticoli_distinta(IN parpArticoliId int, IN parArticoliId int, IN parQnt double(15,3), OUT parRetVal int)
BEGIN
  IF EXISTS (SELECT 1 FROM articoli_padcom WHERE articoliid = parpArticoliId AND TipoDistinta IS NOT NULL) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_NUOVA_AGGIORNARE_IL_PROGRAMMA';
  END IF;
  Insert into articoli_distinta set
    pArticoliId=parpArticoliId,
    ArticoliId=parArticoliId,
    Qnt=parQnt;
Select max(id) into parRetVal from articoli_distinta;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS DelDistinta;
DELIMITER $$
CREATE PROCEDURE DelDistinta(IN parPArticoliId int)
BEGIN
  IF EXISTS (SELECT 1 FROM articoli_padcom WHERE articoliid = parPArticoliId AND TipoDistinta IS NOT NULL) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_DISTINTA_NUOVA_AGGIORNARE_IL_PROGRAMMA';
  END IF;
  Delete From articoli_distinta
Where PArticoliId=parPArticoliId;
END$$
DELIMITER ;

SET SESSION sql_mode = @ks_sql_mode_prima;
-- controllo finale
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Descrizione1', 'Abilitato', 'PrezzoAcquisto')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('id', 'articoliid', 'Tipo')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'DataOperazione')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoMedio', 'UltimoCosto', 'CostoValorizzazione', 'DataUltimoCosto', 'DataCalcolo')) OR (TABLE_NAME = 'articoli_listini' AND COLUMN_NAME IN ('id', 'ArticoliId', 'NListino', 'PrezzoAcquisto', 'Ricarico', 'PrezzoVendita', 'sconto1', 'sconto2', 'iva', 'Prezzo', 'PrezzoIvato', 'PrezzoRC')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'iva' AND COLUMN_NAME IN ('id', 'Valore'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('articoli', 'articoli_padcom', 'articoli_distinta', 'articoli_costi', 'articoli_listini', 'articoli_giacenze', 'iva') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta' AND COLUMN_TYPE = 'char(1)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_i1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j1 = IF(@ks_i1 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_i2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j2 = IF(@ks_i2 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe');
SET @ks_w1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe') = 'id,pArticoliId,ArticoliId,RigaDiCosto,Codice,Descrizione,Qnt,CostoUnitario,CostoRiga,Disponibile,Abilitato,HaDistinta,Note,DataOperazione,CodicePadre,DescrizionePadre', 1, 0);
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata');
SET @ks_w2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata') = 'id,Codice,Descrizione1,Abilitato,TipoDistinta,Righe,Costo,PrezzoListino1,PrezzoIvatoListino1,Margine,PuoiFarne,Giacenza,ComponentiDisattivati,ComponentiSenzaCosto,CostoSalvato,DataCalcoloCosto,DataOperazione', 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('DistintaBaseRicalcolaCosti|5727453e272ef82be8f895b614f1f688c312e0111b26cc6ed9d02c4f22339a2e|45816bcbe25aca48f1fb2543376fe9422d0e8321c505eae62e2d5d9ed78310b2', 'DistintaBaseSalva|8bf1f0b76c7079fcf315650ac11986e77133c288fe84ae1fb6a44189621e0fbd|cb420ece168c6a2618f01a799f096f47a9ab4c9a6dd09f247d85ceb82ab4c5f8', 'DistintaBaseElimina|e5811aca1de68dc515b8ae58fbad4ebf07e87c3adb15bc6e96b4f81750d7c682|e5f9a7db89073f6ad326b74c66b91d53920fc98297350cdcf3955a6b2a77dbdd', 'DistintaBasePrezzi|23e63eb52acd3610b5e46b8a4082ecaf3990c431ec01bbff97108195dd68c014|80ef53a1eec0b9a471cdf1af0083cd025a4f75b47cf3e58c08784b7e4a756b1d'));
SET @ks_op = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|daa37eeb40beb32a4f086d129d6c2ec031635beaa089524f7193a4cd5cbbd0cc', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|92f2251a2840cd61979e1ac4f29446e8f20d024b825f1ad10e352e62d01517cd') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|nascosto', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|nascosto'))));
SET @ks_rg = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|52906369dbb46ba6da063fc8c099ba4857c73645ed1155015f8fd9d8b587208d', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|9b8dc91af851bd8851299e262b38fcdc4e5138b6a20d94ecce86679d5b9e9224'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 38 AND @ks_eng = 7 AND (@ks_c1 = 0 OR @ks_g1 = 1) AND (@ks_c2 = 0 OR @ks_g2 = 1) AND (@ks_c3 = 0 OR @ks_g3 = 1) AND (@ks_c4 = 0 OR @ks_g4 = 1) AND (@ks_i1 = 0 OR @ks_j1 = 1) AND (@ks_i2 = 0 OR @ks_j2 = 1) AND (@ks_v1 = 0 OR @ks_w1 = 1) AND (@ks_v2 = 0 OR @ks_w2 = 1) AND @ks_op = 2 AND @ks_ro + @ks_rg = 2, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_g1 = 1 AND @ks_g2 = 1 AND @ks_g3 = 1 AND @ks_g4 = 1 AND @ks_j1 = 1 AND @ks_j2 = 1 AND @ks_w1 = 1 AND @ks_w2 = 1 AND @ks_rn = 4 AND @ks_rg = 2, 'DISTINTA_BASE_DB_ROUTINE_OK', 'STOP: routine non complete, rieseguire questo blocco') AS Esito,
       @ks_rn AS RoutineNuoveGiuste_su_4, @ks_rg AS RoutineVecchieColRifiuto_su_2;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261224_DISTINTA_BASE_DB_1A_verify.sql

```sql
-- GESTIONALE-DISTINTA-BASE-DB-1A (verify, SOLA LETTURA). Esito atteso: DISTINTA_BASE_DB_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi di Newarticoli_distinta e DelDistinta sono stati letti da taikun (copia del 23/12/2026): se il corpo
-- non e leggibile dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-24 00:00:00';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Descrizione1', 'Abilitato', 'PrezzoAcquisto')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('id', 'articoliid', 'Tipo')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'DataOperazione')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoMedio', 'UltimoCosto', 'CostoValorizzazione', 'DataUltimoCosto', 'DataCalcolo')) OR (TABLE_NAME = 'articoli_listini' AND COLUMN_NAME IN ('id', 'ArticoliId', 'NListino', 'PrezzoAcquisto', 'Ricarico', 'PrezzoVendita', 'sconto1', 'sconto2', 'iva', 'Prezzo', 'PrezzoIvato', 'PrezzoRC')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'iva' AND COLUMN_NAME IN ('id', 'Valore'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('articoli', 'articoli_padcom', 'articoli_distinta', 'articoli_costi', 'articoli_listini', 'articoli_giacenze', 'iva') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta' AND COLUMN_TYPE = 'char(1)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_i1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j1 = IF(@ks_i1 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_i2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j2 = IF(@ks_i2 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe');
SET @ks_w1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe') = 'id,pArticoliId,ArticoliId,RigaDiCosto,Codice,Descrizione,Qnt,CostoUnitario,CostoRiga,Disponibile,Abilitato,HaDistinta,Note,DataOperazione,CodicePadre,DescrizionePadre', 1, 0);
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata');
SET @ks_w2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata') = 'id,Codice,Descrizione1,Abilitato,TipoDistinta,Righe,Costo,PrezzoListino1,PrezzoIvatoListino1,Margine,PuoiFarne,Giacenza,ComponentiDisattivati,ComponentiSenzaCosto,CostoSalvato,DataCalcoloCosto,DataOperazione', 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('DistintaBaseRicalcolaCosti|5727453e272ef82be8f895b614f1f688c312e0111b26cc6ed9d02c4f22339a2e|45816bcbe25aca48f1fb2543376fe9422d0e8321c505eae62e2d5d9ed78310b2', 'DistintaBaseSalva|8bf1f0b76c7079fcf315650ac11986e77133c288fe84ae1fb6a44189621e0fbd|cb420ece168c6a2618f01a799f096f47a9ab4c9a6dd09f247d85ceb82ab4c5f8', 'DistintaBaseElimina|e5811aca1de68dc515b8ae58fbad4ebf07e87c3adb15bc6e96b4f81750d7c682|e5f9a7db89073f6ad326b74c66b91d53920fc98297350cdcf3955a6b2a77dbdd', 'DistintaBasePrezzi|23e63eb52acd3610b5e46b8a4082ecaf3990c431ec01bbff97108195dd68c014|80ef53a1eec0b9a471cdf1af0083cd025a4f75b47cf3e58c08784b7e4a756b1d'));
SET @ks_op = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|daa37eeb40beb32a4f086d129d6c2ec031635beaa089524f7193a4cd5cbbd0cc', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|92f2251a2840cd61979e1ac4f29446e8f20d024b825f1ad10e352e62d01517cd') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|nascosto', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|nascosto'))));
SET @ks_rg = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|52906369dbb46ba6da063fc8c099ba4857c73645ed1155015f8fd9d8b587208d', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|9b8dc91af851bd8851299e262b38fcdc4e5138b6a20d94ecce86679d5b9e9224'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 38 AND @ks_eng = 7 AND (@ks_c1 = 0 OR @ks_g1 = 1) AND (@ks_c2 = 0 OR @ks_g2 = 1) AND (@ks_c3 = 0 OR @ks_g3 = 1) AND (@ks_c4 = 0 OR @ks_g4 = 1) AND (@ks_i1 = 0 OR @ks_j1 = 1) AND (@ks_i2 = 0 OR @ks_j2 = 1) AND (@ks_v1 = 0 OR @ks_w1 = 1) AND (@ks_v2 = 0 OR @ks_w2 = 1) AND @ks_op = 2 AND @ks_ro + @ks_rg = 2, 1, 0);
SELECT @ks_verok AS VersioneOk, IF(@ks_priv = 13, 1, 0) AS PrivilegiOk, IF(@ks_base = 38 AND @ks_eng = 7, 1, 0) AS TabelleDiPartenzaOk,
       CONCAT(@ks_c1, @ks_c2, @ks_c3, @ks_c4) AS ColonneNuovePresenti, CONCAT(@ks_g1, @ks_g2, @ks_g3, @ks_g4) AS ColonneNuoveGiuste,
       CONCAT(@ks_i1, @ks_i2) AS IndiciPresenti, CONCAT(@ks_j1, @ks_j2) AS IndiciGiusti, CONCAT(@ks_v1, @ks_v2) AS VistePresenti, CONCAT(@ks_w1, @ks_w2) AS VisteGiuste,
       @ks_rp AS RoutineNuovePresenti, @ks_rn AS RoutineNuoveGiuste_su_4, @ks_ro AS RoutineVecchieDiPartenza, @ks_rg AS RoutineVecchieColRifiuto_su_2,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_g1 = 1 AND @ks_g2 = 1 AND @ks_g3 = 1 AND @ks_g4 = 1 AND @ks_j1 = 1 AND @ks_j2 = 1 AND @ks_w1 = 1 AND @ks_w2 = 1 AND @ks_rn = 4 AND @ks_rg = 2, 'DISTINTA_BASE_DB_VERIFY_OK', 'STOP: schema non completo') AS Esito;
SELECT (SELECT COUNT(*) FROM vdistintabasetestata) AS DistinteNellElenco, (SELECT COUNT(*) FROM vdistintabaserighe) AS RigheNelleDistinte,
       (SELECT COUNT(*) FROM articoli_padcom WHERE TipoDistinta IS NOT NULL) AS TestateConIlTipoNuovo;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261224_DISTINTA_BASE_DB_1A_rollback.sql

```sql
-- GESTIONALE-DISTINTA-BASE-DB-1A (rollback): rimette le due routine vecchie com erano, toglie le quattro procedure nuove, le due viste, i due indici e le quattro colonne.
-- Serve la conferma, eseguita prima nella stessa sessione:  SET @KeepStoreConfirmDistintaBaseRollback = 1;
-- Si rifiuta (STOP, nessuna scrittura) se le colonne nuove contengono dati: prima si eliminano le distinte nuove dal programma.
-- Esito atteso: DISTINTA_BASE_DB_ROLLBACK_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- o manca la conferma, mette la sessione in SOLA LETTURA e poi si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi di Newarticoli_distinta e DelDistinta sono stati letti da taikun (copia del 23/12/2026): se il corpo
-- non e leggibile dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-24 00:00:00';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmDistintaBaseRollback, 0) = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(COALESCE(@KeepStoreConfirmDistintaBaseRollback, 0) = 1, 'SELECT ''CONFERMA_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Descrizione1', 'Abilitato', 'PrezzoAcquisto')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('id', 'articoliid', 'Tipo')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'DataOperazione')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoMedio', 'UltimoCosto', 'CostoValorizzazione', 'DataUltimoCosto', 'DataCalcolo')) OR (TABLE_NAME = 'articoli_listini' AND COLUMN_NAME IN ('id', 'ArticoliId', 'NListino', 'PrezzoAcquisto', 'Ricarico', 'PrezzoVendita', 'sconto1', 'sconto2', 'iva', 'Prezzo', 'PrezzoIvato', 'PrezzoRC')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'iva' AND COLUMN_NAME IN ('id', 'Valore'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('articoli', 'articoli_padcom', 'articoli_distinta', 'articoli_costi', 'articoli_listini', 'articoli_giacenze', 'iva') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta' AND COLUMN_TYPE = 'char(1)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_i1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j1 = IF(@ks_i1 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_i2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j2 = IF(@ks_i2 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe');
SET @ks_w1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe') = 'id,pArticoliId,ArticoliId,RigaDiCosto,Codice,Descrizione,Qnt,CostoUnitario,CostoRiga,Disponibile,Abilitato,HaDistinta,Note,DataOperazione,CodicePadre,DescrizionePadre', 1, 0);
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata');
SET @ks_w2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata') = 'id,Codice,Descrizione1,Abilitato,TipoDistinta,Righe,Costo,PrezzoListino1,PrezzoIvatoListino1,Margine,PuoiFarne,Giacenza,ComponentiDisattivati,ComponentiSenzaCosto,CostoSalvato,DataCalcoloCosto,DataOperazione', 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('DistintaBaseRicalcolaCosti|5727453e272ef82be8f895b614f1f688c312e0111b26cc6ed9d02c4f22339a2e|45816bcbe25aca48f1fb2543376fe9422d0e8321c505eae62e2d5d9ed78310b2', 'DistintaBaseSalva|8bf1f0b76c7079fcf315650ac11986e77133c288fe84ae1fb6a44189621e0fbd|cb420ece168c6a2618f01a799f096f47a9ab4c9a6dd09f247d85ceb82ab4c5f8', 'DistintaBaseElimina|e5811aca1de68dc515b8ae58fbad4ebf07e87c3adb15bc6e96b4f81750d7c682|e5f9a7db89073f6ad326b74c66b91d53920fc98297350cdcf3955a6b2a77dbdd', 'DistintaBasePrezzi|23e63eb52acd3610b5e46b8a4082ecaf3990c431ec01bbff97108195dd68c014|80ef53a1eec0b9a471cdf1af0083cd025a4f75b47cf3e58c08784b7e4a756b1d'));
SET @ks_op = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|daa37eeb40beb32a4f086d129d6c2ec031635beaa089524f7193a4cd5cbbd0cc', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|92f2251a2840cd61979e1ac4f29446e8f20d024b825f1ad10e352e62d01517cd') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|nascosto', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|nascosto'))));
SET @ks_rg = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|52906369dbb46ba6da063fc8c099ba4857c73645ed1155015f8fd9d8b587208d', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|9b8dc91af851bd8851299e262b38fcdc4e5138b6a20d94ecce86679d5b9e9224'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 38 AND @ks_eng = 7 AND (@ks_c1 = 0 OR @ks_g1 = 1) AND (@ks_c2 = 0 OR @ks_g2 = 1) AND (@ks_c3 = 0 OR @ks_g3 = 1) AND (@ks_c4 = 0 OR @ks_g4 = 1) AND (@ks_i1 = 0 OR @ks_j1 = 1) AND (@ks_i2 = 0 OR @ks_j2 = 1) AND (@ks_v1 = 0 OR @ks_w1 = 1) AND (@ks_v2 = 0 OR @ks_w2 = 1) AND @ks_op = 2 AND @ks_ro + @ks_rg = 2, 1, 0);
SET @ks_d1 = 0;
SET @ks_d2 = 0;
SET @ks_s = IF(@ks_g1 = 1, 'SELECT COUNT(*) INTO @ks_d1 FROM articoli_padcom WHERE TipoDistinta IS NOT NULL', 'SELECT 0 INTO @ks_d1');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_g2 = 1 AND @ks_g3 = 1 AND @ks_g4 = 1, 'SELECT COUNT(*) INTO @ks_d2 FROM articoli_distinta WHERE Descrizione IS NOT NULL OR Note IS NOT NULL OR Costo <> 0', IF(@ks_c2 + @ks_c3 + @ks_c4 = 0, 'SELECT 0 INTO @ks_d2', 'SELECT 1 INTO @ks_d2'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT @ks_d1 AS TestateConIlTipoNuovo, @ks_d2 AS RigheConDatiNuovi;
SET @ks_pre = IF(@ks_pre = 1 AND @ks_d1 = 0 AND @ks_d2 = 0, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmDistintaBaseRollback, 0) = 1 AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmDistintaBaseRollback, 0) = 1, IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;
SET @ks_sql_mode_prima = @@session.sql_mode;

-- routine vecchie com erano
SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';

DROP PROCEDURE IF EXISTS Newarticoli_distinta;
DELIMITER $$
CREATE PROCEDURE Newarticoli_distinta(IN parpArticoliId int, IN parArticoliId int, IN parQnt double(15,3), OUT parRetVal int)
BEGIN
  Insert into articoli_distinta set
    pArticoliId=parpArticoliId,
    ArticoliId=parArticoliId,
    Qnt=parQnt;
Select max(id) into parRetVal from articoli_distinta;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS DelDistinta;
DELIMITER $$
CREATE PROCEDURE DelDistinta(IN parPArticoliId int)
BEGIN
  Delete From articoli_distinta
Where PArticoliId=parPArticoliId;
END$$
DELIMITER ;

-- procedure nuove
DROP PROCEDURE IF EXISTS DistintaBaseRicalcolaCosti;
DROP PROCEDURE IF EXISTS DistintaBaseSalva;
DROP PROCEDURE IF EXISTS DistintaBaseElimina;
DROP PROCEDURE IF EXISTS DistintaBasePrezzi;
SET SESSION sql_mode = @ks_sql_mode_prima;
-- viste (prima la testata, che legge le righe)
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmDistintaBaseRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_v2 = 1, 'DROP VIEW vdistintabasetestata', 'SELECT ''vdistintabasetestata: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmDistintaBaseRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_v1 = 1, 'DROP VIEW vdistintabaserighe', 'SELECT ''vdistintabaserighe: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- indici
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmDistintaBaseRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_i1 = 1, 'ALTER TABLE articoli_padcom DROP INDEX idx_ArticoliId', 'SELECT ''articoli_padcom.idx_ArticoliId: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmDistintaBaseRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_i2 = 1, 'ALTER TABLE articoli_distinta DROP INDEX idx_ArticoliId', 'SELECT ''articoli_distinta.idx_ArticoliId: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- colonne
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmDistintaBaseRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_c4 = 1, 'ALTER TABLE articoli_distinta DROP COLUMN Note', 'SELECT ''articoli_distinta.Note: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmDistintaBaseRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_c3 = 1, 'ALTER TABLE articoli_distinta DROP COLUMN Costo', 'SELECT ''articoli_distinta.Costo: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmDistintaBaseRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_c2 = 1, 'ALTER TABLE articoli_distinta DROP COLUMN Descrizione', 'SELECT ''articoli_distinta.Descrizione: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmDistintaBaseRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_c1 = 1, 'ALTER TABLE articoli_padcom DROP COLUMN TipoDistinta', 'SELECT ''articoli_padcom.TipoDistinta: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- controllo finale
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Descrizione1', 'Abilitato', 'PrezzoAcquisto')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('id', 'articoliid', 'Tipo')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'DataOperazione')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoMedio', 'UltimoCosto', 'CostoValorizzazione', 'DataUltimoCosto', 'DataCalcolo')) OR (TABLE_NAME = 'articoli_listini' AND COLUMN_NAME IN ('id', 'ArticoliId', 'NListino', 'PrezzoAcquisto', 'Ricarico', 'PrezzoVendita', 'sconto1', 'sconto2', 'iva', 'Prezzo', 'PrezzoIvato', 'PrezzoRC')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'iva' AND COLUMN_NAME IN ('id', 'Valore'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('articoli', 'articoli_padcom', 'articoli_distinta', 'articoli_costi', 'articoli_listini', 'articoli_giacenze', 'iva') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME = 'TipoDistinta' AND COLUMN_TYPE = 'char(1)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Descrizione' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Costo' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME = 'Note' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_i1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j1 = IF(@ks_i1 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_padcom' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_i2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId');
SET @ks_j2 = IF(@ks_i2 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_distinta' AND INDEX_NAME = 'idx_ArticoliId' AND NON_UNIQUE = 1 AND SEQ_IN_INDEX = 1 AND LOWER(COLUMN_NAME) = 'articoliid' AND SUB_PART IS NULL) = 1, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe');
SET @ks_w1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe') = 'id,pArticoliId,ArticoliId,RigaDiCosto,Codice,Descrizione,Qnt,CostoUnitario,CostoRiga,Disponibile,Abilitato,HaDistinta,Note,DataOperazione,CodicePadre,DescrizionePadre', 1, 0);
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata');
SET @ks_w2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata' AND TABLE_TYPE = 'VIEW') = 1 AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabasetestata') = 'id,Codice,Descrizione1,Abilitato,TipoDistinta,Righe,Costo,PrezzoListino1,PrezzoIvatoListino1,Margine,PuoiFarne,Giacenza,ComponentiDisattivati,ComponentiSenzaCosto,CostoSalvato,DataCalcoloCosto,DataOperazione', 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('DistintaBaseRicalcolaCosti', 'DistintaBaseSalva', 'DistintaBaseElimina', 'DistintaBasePrezzi') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('DistintaBaseRicalcolaCosti|5727453e272ef82be8f895b614f1f688c312e0111b26cc6ed9d02c4f22339a2e|45816bcbe25aca48f1fb2543376fe9422d0e8321c505eae62e2d5d9ed78310b2', 'DistintaBaseSalva|8bf1f0b76c7079fcf315650ac11986e77133c288fe84ae1fb6a44189621e0fbd|cb420ece168c6a2618f01a799f096f47a9ab4c9a6dd09f247d85ceb82ab4c5f8', 'DistintaBaseElimina|e5811aca1de68dc515b8ae58fbad4ebf07e87c3adb15bc6e96b4f81750d7c682|e5f9a7db89073f6ad326b74c66b91d53920fc98297350cdcf3955a6b2a77dbdd', 'DistintaBasePrezzi|23e63eb52acd3610b5e46b8a4082ecaf3990c431ec01bbff97108195dd68c014|80ef53a1eec0b9a471cdf1af0083cd025a4f75b47cf3e58c08784b7e4a756b1d'));
SET @ks_op = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|daa37eeb40beb32a4f086d129d6c2ec031635beaa089524f7193a4cd5cbbd0cc', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|92f2251a2840cd61979e1ac4f29446e8f20d024b825f1ad10e352e62d01517cd') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|nascosto', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|nascosto'))));
SET @ks_rg = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newarticoli_distinta', 'DelDistinta') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('Newarticoli_distinta|f2efb8d451ac37e0a881f58e996b76bac101e00e4d325e1eeea87c1680abde23|52906369dbb46ba6da063fc8c099ba4857c73645ed1155015f8fd9d8b587208d', 'DelDistinta|29d6e450cb5ac02e6b79117fd39d1efbd3bf7b9bfdd38ff40560e1cd5dcbb072|9b8dc91af851bd8851299e262b38fcdc4e5138b6a20d94ecce86679d5b9e9224'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 38 AND @ks_eng = 7 AND (@ks_c1 = 0 OR @ks_g1 = 1) AND (@ks_c2 = 0 OR @ks_g2 = 1) AND (@ks_c3 = 0 OR @ks_g3 = 1) AND (@ks_c4 = 0 OR @ks_g4 = 1) AND (@ks_i1 = 0 OR @ks_j1 = 1) AND (@ks_i2 = 0 OR @ks_j2 = 1) AND (@ks_v1 = 0 OR @ks_w1 = 1) AND (@ks_v2 = 0 OR @ks_w2 = 1) AND @ks_op = 2 AND @ks_ro + @ks_rg = 2, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmDistintaBaseRollback, 0) = 1 AND @ks_pre = 1 AND @ks_c1 = 0 AND @ks_c2 = 0 AND @ks_c3 = 0 AND @ks_c4 = 0 AND @ks_i1 = 0 AND @ks_i2 = 0 AND @ks_v1 = 0 AND @ks_v2 = 0 AND @ks_rp = 0 AND @ks_ro = 2, 'DISTINTA_BASE_DB_ROLLBACK_OK', 'STOP: ritorno non completo, rieseguire questo blocco') AS Esito,
       CONCAT(@ks_c1, @ks_c2, @ks_c3, @ks_c4) AS ColonneRimaste, CONCAT(@ks_i1, @ks_i2) AS IndiciRimasti, CONCAT(@ks_v1, @ks_v2) AS VisteRimaste, @ks_rp AS RoutineNuoveRimaste, @ks_ro AS RoutineVecchieDiPartenza_su_2;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
SET @ks_d1 = NULL;
SET @ks_d2 = NULL;
SET @KeepStoreConfirmDistintaBaseRollback = NULL;
```
