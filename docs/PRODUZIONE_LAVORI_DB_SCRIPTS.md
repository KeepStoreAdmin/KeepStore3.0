# Lavori di produzione e numeri di serie: script del database (1B)

Passi 1 e 2 della «Produzione completa» ([progetto](decisioni/GESTIONALE-PRODUZIONE-2A.md)): il **lavoro** da fare, con componenti propri, ordine del cliente e consegna, e i **numeri di serie** montati. È un solo script: sostituisce quello del passo 1 (blocchi `_1A_`, da non usare più) e va bene **sia se quello non è mai stato eseguito sia se lo è già stato**. Serve prima lo [script della produzione di base](PRODUZIONE_DB_SCRIPTS.md), già eseguito su `taikun` il 24/12/2026.

**Stato:** provato sul LAB (copia di `taikun` del 23/12/2026) con `Tools/Test-ProduzioneLavoriDb.ps1`. **Eseguito** su `taikun` dal PO il 27/12/2026 (riferito dal PO).

## 1. Che cosa cambia

| Oggetto | Che cosa fa |
|---|---|
| `produzione`, `produzione_righe` | Sette colonne nuove in fondo e un indice. Nessuna tabella nuova, nessun dato cambiato: le produzioni già fatte restano «pronte». |
| `vproduzione` | La stessa vista con le colonne nuove in fondo: stato, consegna, ordine, cliente, avviso sull'ordine. |
| `vproduzione_lavori_righe` | Componenti di ogni lavoro con disponibile, mancante e costo. È l'unico conto del «manca»: lo leggono il programma e la routine. |
| `vproduzione_da_ordini` | Righe d'ordine da produrre, al netto dei lavori già aperti e dei pezzi pronti non ancora spediti. |
| `ProduzioneLavoroSalva` | Crea o cambia un lavoro aperto e **impegna** i componenti. |
| `ProduzioneLavoroPronto` | Chiude il lavoro: scioglie il suo impegno, scarica i componenti, carica il prodotto. |
| `ProduzioneLavoroAnnulla` | Annulla un lavoro aperto e scioglie il suo impegno. |
| `ProduzioneSalva` | Produzione già fatta in un passo solo; dal 27/12/2026 il programma non la chiama più; le taglie e i colori la fermano solo per gli articoli che li hanno, non più per tutta l'azienda. |
| `ProduzioneAnnulla` | Come prima, ma rifiuta un lavoro ancora aperto. |
| `ArticoloInDocumenti` | Il tasto «Correggi» conta solo i lavori pronti, alla data in cui sono finiti. |
| `produzione_seriali` | Tabella che c'era già, vuota e mai usata: due indici (`ProduzioneId`, `Seriale`), nessuna colonna nuova. |
| `vproduzione_seriali` | La stessa vista con lavoro, prodotto, ordine e cliente; non mostra i lavori annullati. |
| `ProduzioneSerialeAggiungi`, `ProduzioneSerialeTogli` | Salvano o tolgono **un** numero di serie. Non toccano giacenze e impegni. |
| `Newproduzione_seriali`, `Modproduzione_seriali`, `Delproduzione_seriali` | Tolte: erano del 2010 e nessun programma le chiama. |

## 2. Come si esegue

1. **Chiudere i gestionali su tutti i PC.**
2. In SQLyog collegarsi a `taikun` **con l'utente `ks_taikun`** (il titolo della finestra mostra `ks_taikun@...`), mai `ADMINROOT`. Attivare «Halt on error».
3. Eseguire, uno alla volta e nell'ordine: **preflight** (sola lettura), **forward**, **routine**, **verify** (sola lettura). Ogni blocco finisce con un esito `PRODUZIONE_LAVORI_DB_..._OK`; con `STOP` o con un errore `KEEPSTORE_STOP_...` ci si ferma e si mandano a Claude le tabelle mostrate.
4. **Riaprire i gestionali** con la versione nuova.
5. Il PO allinea gli altri database da `taikun` col programma di allineamento.

Ogni blocco controlla da solo database e utente (confronto esatto): se non sono quelli prescritti non scrive nulla. I blocchi sono ripetibili. Dopo questo script i blocchi della produzione di base non si rieseguono più: si fermano da soli. Il **rollback** chiede `SET @KeepStoreConfirmProduzioneLavoriRollback = 1;` e si rifiuta se ci sono lavori aperti; riporta sempre alla produzione di base e lascia i numeri di serie nella tabella.

## 3. Campi nuovi (dichiarazione)

| Tabella | Campo | Tipo | Predefinito | NULL | Significato |
|---|---|---|---|---|---|
| `produzione` | `Stato` | `tinyint` | `2` | no | 0 da fare, 1 in lavorazione, 2 pronto. |
| `produzione` | `DataConsegna` | `date` | `NULL` | sì | Giorno promesso al cliente. |
| `produzione` | `DataPronto` | `date` | `NULL` | sì | Giorno in cui il lavoro è finito e il magazzino si è mosso. |
| `produzione` | `UtentePronto` | `varchar(100)` utf8mb4 | `NULL` | sì | Operatore che lo ha chiuso. |
| `produzione` | `DocumentiRigheId` | `int` | `NULL` | sì | Riga dell'ordine per cui si produce. |
| `produzione` | `Versione` | `int` | `0` | no | Sale a ogni modifica: due operatori non si sovrascrivono. |
| `produzione_righe` | `QntImpegnata` | `decimal(15,5)` | `0.00000` | no | Quanto questo lavoro tiene impegnato di quel componente. Zero nei lavori pronti e annullati. |

Indici nuovi: `produzione.idx_DocumentiRigheId`, `produzione_seriali.idx_seriali_ProduzioneId`, `produzione_seriali.idx_seriali_Seriale`.

## 4. Regole

- **Impegno.** Un lavoro aperto aumenta `articoli_giacenze.Impegnata` del magazzino 1, quindi il sito non vende quei pezzi. Il lavoro scioglie solo ciò che ha impegnato lui; l'impegno di un articolo non scende mai sotto quello degli altri lavori aperti e non diventa mai negativo.
- **Componenti.** Sono una copia della distinta: si cambiano nel lavoro, la distinta non cambia.
- **Se manca un componente** si può sempre salvare il lavoro. Alla chiusura il programma avvisa; se l'operatore conferma, la giacenza va sotto zero.
- **Costo.** Si calcola alla chiusura dai componenti usati davvero, più le righe di costo della distinta.
- **Da ordini.** Ordini aperti che impegnano merce (non annullati, spediti o evasi), magazzino 1, prodotti con distinta Kit o Assemblato. Da produrre = evadibile, meno i pezzi dei lavori aperti, meno i pezzi pronti non ancora usciti. Si considera che escano prima i pezzi prodotti: se si spedisce dalla scorta la stima può essere alta, per questo accanto si vede la giacenza.
- **Numeri di serie.** Ogni lettura si salva subito, su un lavoro da fare, in lavorazione o pronto, mai annullato. Vale per i componenti del lavoro e per il prodotto. Non più numeri dei pezzi; mai due volte lo stesso nello stesso componente. Se il numero è già montato in un altro lavoro il programma lo dice e l'operatore può proseguire. Togliendo un componente dal lavoro vanno via anche i suoi numeri.
- **Taglie e colori.** Un prodotto o un componente con varianti non si produce ancora (passo 4).

## 5. Come le chiama il programma

Mai dentro una transazione aperta dal programma (`ExecStoreNoTrn`).

- `ProduzioneLavoroSalva(parId, parArticoliId, parQnt, parStato, parDataConsegna, parDocumentiRigheId, parNote, parRighe, parImpronta, parRichiesta, parVersione, parUtente, parProsegui, OUT parRetVal)`: `parId = 0` crea. `parRighe` è un elenco JSON `[{"ArticoliId":1,"Qnt":2,"Note":""}]` con le quantità per un pezzo; `NULL` copia la distinta (nuovo) o lascia i componenti com'erano (modifica). L'ordine si sceglie solo alla creazione.
- `ProduzioneLavoroPronto(parId, parVersione, parUtente, parProsegui, OUT parRetVal)`.
- `ProduzioneLavoroAnnulla(parId, parVersione, parUtente, OUT parRetVal)`.
- `ProduzioneSerialeAggiungi(parProduzioneId, parArticoliId, parSeriale, parProsegui, OUT parRetVal)`: `parRetVal` è l'id del numero salvato.
- `ProduzioneSerialeTogli(parId, parProduzioneId, OUT parRetVal)`.

## 6. Limite noto

Chi riscrive a mano l'impegnato (Rettifica inventario, griglia delle giacenze nella scheda articolo) può ancora togliere prenotazioni, dei lavori come degli ordini: succedeva già prima.

## 20261226_PRODUZIONE_LAVORI_DB_1B_preflight.sql

```sql
-- GESTIONALE-PRODUZIONE-SERIALI-1A (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1 e PRODUZIONE_LAVORI_DB_PREFLIGHT_OK. Con STOP o con un errore KEEPSTORE_STOP: fermarsi e mandare a Claude le tabelle mostrate.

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
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'produzione' AND COLUMN_NAME IN ('id', 'NProduzione', 'DataProduzione', 'pArticoliId', 'Qnt', 'TipoDistinta', 'CostoUnitario', 'Note', 'Utente', 'DataOperazione', 'Annullata', 'DataAnnullo', 'UtenteAnnullo', 'Richiesta')) OR (TABLE_NAME = 'produzione_righe' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'pArticoliId', 'ArticoliId', 'Qnt', 'QntUnitaria', 'Note')) OR (TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Ean', 'Descrizione1', 'PrezzoAcquisto', 'UmId')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoValorizzazione')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('articoliid', 'TipoDistinta')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'Note')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'articoli_tagliecolori' AND COLUMN_NAME IN ('ArticoliId')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'NDocumento', 'DataDocumento', 'StatiId', 'UtentiId', 'TipoDocumentiId')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('id', 'DocumentiId', 'ArticoliId', 'Qnt', 'QntEvasa', 'QntEvadibile', 'MagazziniId', 'TCid')) OR (TABLE_NAME = 'produzione_seriali' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Seriale')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Descrizione', 'ImpegnaQnt')) OR (TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('id', 'RagioneSociale', 'CognomeNome'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('produzione', 'produzione_righe', 'produzione_seriali', 'articoli_giacenze') AND ENGINE = 'InnoDB');
SET @ks_dist = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND COLUMN_NAME IN ('pArticoliId', 'ArticoliId', 'CostoRiga'));
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '2' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''));
SET @ks_i = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND INDEX_NAME = 'idx_DocumentiRigheId');
SET @ks_vn = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova,Ean,Stato,DataConsegna,DataPronto,UtentePronto,DocumentiRigheId,Versione,DocumentiId,NDocumento,DataDocumento,Cliente,OrdineAvviso', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_lavori_righe') = 'id,ProduzioneId,ArticoliId,Codice,Descrizione,UmId,Qnt,QntUnitaria,QntImpegnata,Note,CostoUnitario,Aperto,Disponibile,Manca', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_da_ordini') = 'DocumentiRigheId,DocumentiId,NDocumento,DataDocumento,TipoDocumento,StatiId,Cliente,ArticoliId,Codice,Descrizione,TipoDistinta,Qnt,QntEvasa,QntEvadibile,InLavorazione,DaProdurre,Giacenza', 1, 0);
SET @ks_vo = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova', 1, 0);
SET @ks_vx = (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vproduzione_lavori_righe', 'vproduzione_da_ordini'));
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli', 'ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneLavoroSalva|9c099345805648e4c313721eb1af346e9a1a885ce465f555e1d5508af62f07e9|7119af4ef6965f25700d3ca2c7cb8d25423b7f5a02f00f07bb286e2b7e513644', 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|3592d21c686e6149ccbf9b2bd24510f3c937780073f0eded1478a3410440ecec', 'ProduzioneLavoroAnnulla|9004da670c2dfdfdc8e67fc99a920642a21a0582fc81e4b102e60ad27c7b6052|a4fb25496f6cd74f995826cc6306ad0613341f6f3c5d59008df622a4c25ae1c5', 'ProduzioneSerialeAggiungi|71d26fa472c7f580c06b1949b54556129d81ae467d81e59fd266cc60a0247c67|871881cc2b3f337592b7272d725e1c0af0b28ea59370774ae87da07a0c7bd648', 'ProduzioneSerialeTogli|974fb8870c04c8efc6e19fab9b647d0f3dfeb3bbfade4d05d22f32cf55e4fdb9|49fd1a791299f55b915e15cc61ff1de65cb0a6adddc98a9cb3f1d56b7e93a576', 'ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|f159ab4b69e4dae88f46dcd54ab1aabdff9974452dd2f0cb3284266066c370ca', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|94142ef88c5f34b3d6aa413ea2564d3a827232f19c40db6b55639ef5d7972ee6')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|680c14ffcebc0a23e28306a2b1462e09aa13440c5758a06d8886521f01213030');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|eefc03589bcdee1319915ff1ca2b07ea794b5c219093b8ecf768502b0847c089', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|a81ad5e5f9b2775bb438cdcc29882271ff5caa358e4f5923b3e388e8b10cfe24')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|94296d79abb77352efaf8ddbd6b7f16330ebadc228c4d84eca82c3cdaaa09bb7');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla', 'ArticoloInDocumenti'));
SET @ks_si = IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_ProduzioneId') = 'produzioneid/1/-', 1, 0) + IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_Seriale') = 'seriale/1/-', 1, 0);
SET @ks_vs = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale,Descrizione,Prodotto,NProduzione,DataProduzione,DataPronto,Stato,ProdottoId,ProdottoCodice,ProdottoDescrizione,DocumentiId,NDocumento,DataDocumento,Cliente', 1, 0);
SET @ks_vt = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale', 1, 0);
SET @ks_sp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newproduzione_seriali', 'Modproduzione_seriali', 'Delproduzione_seriali'));
SET @ks_tp = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.EVENT_OBJECT_TABLE IN ('produzione', 'produzione_righe', 'produzione_seriali'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 66 AND @ks_eng = 4 AND @ks_dist = 3 AND (SUBSTRING(@ks_c, 1, 1) = 0 OR SUBSTRING(@ks_g, 1, 1) = 1) AND (SUBSTRING(@ks_c, 2, 1) = 0 OR SUBSTRING(@ks_g, 2, 1) = 1) AND (SUBSTRING(@ks_c, 3, 1) = 0 OR SUBSTRING(@ks_g, 3, 1) = 1) AND (SUBSTRING(@ks_c, 4, 1) = 0 OR SUBSTRING(@ks_g, 4, 1) = 1) AND (SUBSTRING(@ks_c, 5, 1) = 0 OR SUBSTRING(@ks_g, 5, 1) = 1) AND (SUBSTRING(@ks_c, 6, 1) = 0 OR SUBSTRING(@ks_g, 6, 1) = 1) AND (SUBSTRING(@ks_c, 7, 1) = 0 OR SUBSTRING(@ks_g, 7, 1) = 1) AND @ks_tp = 0 AND (@ks_vo = 1 OR @ks_vn = 3 OR @ks_vx > 0) AND @ks_vs + @ks_vt = 1 AND @ks_r3 = 3 AND @ks_ro + @ks_rn >= 3, 1, 0);
SELECT @ks_verok AS VersioneOk, IF(@ks_priv = 13, 1, 0) AS PrivilegiOk, IF(@ks_base = 66 AND @ks_eng = 4 AND @ks_dist = 3, 1, 0) AS TabelleDiPartenzaOk,
       @ks_c AS ColonneNuovePresenti, @ks_g AS ColonneNuoveGiuste, @ks_i AS IndiceNuovo, @ks_vn AS VisteNuove_su_3, @ks_vo AS VistaDiPartenza,
       @ks_rn AS RoutineNuoveGiuste_su_8, @ks_ro AS RoutineDiPartenza_su_3, @ks_si AS IndiciSeriali_su_2, @ks_vs AS VistaSerialiNuova, @ks_sp AS RoutineSerialiVecchie, @ks_tp AS TriggerVecchi,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'PRODUZIONE_LAVORI_DB_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SELECT r.ROUTINE_NAME AS Routine, r.LAST_ALTERED AS UltimaModifica, CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) AS Impronta
  FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla', 'ArticoloInDocumenti') ORDER BY r.ROUTINE_NAME;
SELECT COUNT(*) AS NumeriDiSerieGiaPresenti FROM produzione_seriali;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261226_PRODUZIONE_LAVORI_DB_1B_forward.sql

```sql
-- GESTIONALE-PRODUZIONE-SERIALI-1A (forward): sette colonne in fondo a due tabelle, tre indici, quattro viste.
-- Nessuna istruzione USE, nessun DEFINER, nessuna routine. Ripetibile. Nessun dato cambiato.
-- Esito atteso: PRODUZIONE_LAVORI_DB_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- mette la sessione in SOLA LETTURA e poi si ferma: nessuna istruzione successiva puo scrivere, anche se lo strumento prosegue dopo l'errore.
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
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'produzione' AND COLUMN_NAME IN ('id', 'NProduzione', 'DataProduzione', 'pArticoliId', 'Qnt', 'TipoDistinta', 'CostoUnitario', 'Note', 'Utente', 'DataOperazione', 'Annullata', 'DataAnnullo', 'UtenteAnnullo', 'Richiesta')) OR (TABLE_NAME = 'produzione_righe' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'pArticoliId', 'ArticoliId', 'Qnt', 'QntUnitaria', 'Note')) OR (TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Ean', 'Descrizione1', 'PrezzoAcquisto', 'UmId')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoValorizzazione')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('articoliid', 'TipoDistinta')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'Note')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'articoli_tagliecolori' AND COLUMN_NAME IN ('ArticoliId')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'NDocumento', 'DataDocumento', 'StatiId', 'UtentiId', 'TipoDocumentiId')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('id', 'DocumentiId', 'ArticoliId', 'Qnt', 'QntEvasa', 'QntEvadibile', 'MagazziniId', 'TCid')) OR (TABLE_NAME = 'produzione_seriali' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Seriale')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Descrizione', 'ImpegnaQnt')) OR (TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('id', 'RagioneSociale', 'CognomeNome'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('produzione', 'produzione_righe', 'produzione_seriali', 'articoli_giacenze') AND ENGINE = 'InnoDB');
SET @ks_dist = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND COLUMN_NAME IN ('pArticoliId', 'ArticoliId', 'CostoRiga'));
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '2' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''));
SET @ks_i = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND INDEX_NAME = 'idx_DocumentiRigheId');
SET @ks_vn = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova,Ean,Stato,DataConsegna,DataPronto,UtentePronto,DocumentiRigheId,Versione,DocumentiId,NDocumento,DataDocumento,Cliente,OrdineAvviso', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_lavori_righe') = 'id,ProduzioneId,ArticoliId,Codice,Descrizione,UmId,Qnt,QntUnitaria,QntImpegnata,Note,CostoUnitario,Aperto,Disponibile,Manca', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_da_ordini') = 'DocumentiRigheId,DocumentiId,NDocumento,DataDocumento,TipoDocumento,StatiId,Cliente,ArticoliId,Codice,Descrizione,TipoDistinta,Qnt,QntEvasa,QntEvadibile,InLavorazione,DaProdurre,Giacenza', 1, 0);
SET @ks_vo = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova', 1, 0);
SET @ks_vx = (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vproduzione_lavori_righe', 'vproduzione_da_ordini'));
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli', 'ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneLavoroSalva|9c099345805648e4c313721eb1af346e9a1a885ce465f555e1d5508af62f07e9|7119af4ef6965f25700d3ca2c7cb8d25423b7f5a02f00f07bb286e2b7e513644', 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|3592d21c686e6149ccbf9b2bd24510f3c937780073f0eded1478a3410440ecec', 'ProduzioneLavoroAnnulla|9004da670c2dfdfdc8e67fc99a920642a21a0582fc81e4b102e60ad27c7b6052|a4fb25496f6cd74f995826cc6306ad0613341f6f3c5d59008df622a4c25ae1c5', 'ProduzioneSerialeAggiungi|71d26fa472c7f580c06b1949b54556129d81ae467d81e59fd266cc60a0247c67|871881cc2b3f337592b7272d725e1c0af0b28ea59370774ae87da07a0c7bd648', 'ProduzioneSerialeTogli|974fb8870c04c8efc6e19fab9b647d0f3dfeb3bbfade4d05d22f32cf55e4fdb9|49fd1a791299f55b915e15cc61ff1de65cb0a6adddc98a9cb3f1d56b7e93a576', 'ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|f159ab4b69e4dae88f46dcd54ab1aabdff9974452dd2f0cb3284266066c370ca', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|94142ef88c5f34b3d6aa413ea2564d3a827232f19c40db6b55639ef5d7972ee6')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|680c14ffcebc0a23e28306a2b1462e09aa13440c5758a06d8886521f01213030');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|eefc03589bcdee1319915ff1ca2b07ea794b5c219093b8ecf768502b0847c089', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|a81ad5e5f9b2775bb438cdcc29882271ff5caa358e4f5923b3e388e8b10cfe24')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|94296d79abb77352efaf8ddbd6b7f16330ebadc228c4d84eca82c3cdaaa09bb7');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla', 'ArticoloInDocumenti'));
SET @ks_si = IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_ProduzioneId') = 'produzioneid/1/-', 1, 0) + IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_Seriale') = 'seriale/1/-', 1, 0);
SET @ks_vs = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale,Descrizione,Prodotto,NProduzione,DataProduzione,DataPronto,Stato,ProdottoId,ProdottoCodice,ProdottoDescrizione,DocumentiId,NDocumento,DataDocumento,Cliente', 1, 0);
SET @ks_vt = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale', 1, 0);
SET @ks_sp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newproduzione_seriali', 'Modproduzione_seriali', 'Delproduzione_seriali'));
SET @ks_tp = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.EVENT_OBJECT_TABLE IN ('produzione', 'produzione_righe', 'produzione_seriali'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 66 AND @ks_eng = 4 AND @ks_dist = 3 AND (SUBSTRING(@ks_c, 1, 1) = 0 OR SUBSTRING(@ks_g, 1, 1) = 1) AND (SUBSTRING(@ks_c, 2, 1) = 0 OR SUBSTRING(@ks_g, 2, 1) = 1) AND (SUBSTRING(@ks_c, 3, 1) = 0 OR SUBSTRING(@ks_g, 3, 1) = 1) AND (SUBSTRING(@ks_c, 4, 1) = 0 OR SUBSTRING(@ks_g, 4, 1) = 1) AND (SUBSTRING(@ks_c, 5, 1) = 0 OR SUBSTRING(@ks_g, 5, 1) = 1) AND (SUBSTRING(@ks_c, 6, 1) = 0 OR SUBSTRING(@ks_g, 6, 1) = 1) AND (SUBSTRING(@ks_c, 7, 1) = 0 OR SUBSTRING(@ks_g, 7, 1) = 1) AND @ks_tp = 0 AND (@ks_vo = 1 OR @ks_vn = 3 OR @ks_vx > 0) AND @ks_vs + @ks_vt = 1 AND @ks_r3 = 3 AND @ks_ro + @ks_rn >= 3, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;

-- PASSO 1, colonne nuove
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 1, 1) = 0, 'ALTER TABLE produzione ADD COLUMN Stato tinyint NOT NULL DEFAULT 2', 'SELECT ''produzione.Stato: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 2, 1) = 0, 'ALTER TABLE produzione ADD COLUMN DataConsegna date NULL DEFAULT NULL', 'SELECT ''produzione.DataConsegna: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 3, 1) = 0, 'ALTER TABLE produzione ADD COLUMN DataPronto date NULL DEFAULT NULL', 'SELECT ''produzione.DataPronto: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 4, 1) = 0, 'ALTER TABLE produzione ADD COLUMN UtentePronto varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'SELECT ''produzione.UtentePronto: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 5, 1) = 0, 'ALTER TABLE produzione ADD COLUMN DocumentiRigheId int NULL DEFAULT NULL', 'SELECT ''produzione.DocumentiRigheId: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 6, 1) = 0, 'ALTER TABLE produzione ADD COLUMN Versione int NOT NULL DEFAULT 0', 'SELECT ''produzione.Versione: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 7, 1) = 0, 'ALTER TABLE produzione_righe ADD COLUMN QntImpegnata decimal(15,5) NOT NULL DEFAULT 0.00000', 'SELECT ''produzione_righe.QntImpegnata: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- PASSO 2, indici
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_i = 0, 'ALTER TABLE produzione ADD INDEX idx_DocumentiRigheId (DocumentiRigheId)', 'SELECT ''idx_DocumentiRigheId: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF((SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_ProduzioneId') = 0, 'ALTER TABLE produzione_seriali ADD INDEX idx_seriali_ProduzioneId (ProduzioneId)', 'SELECT ''idx_seriali_ProduzioneId: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF((SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_Seriale') = 0, 'ALTER TABLE produzione_seriali ADD INDEX idx_seriali_Seriale (Seriale)', 'SELECT ''idx_seriali_Seriale: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- PASSO 3, viste
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'CREATE OR REPLACE VIEW vproduzione AS SELECT p.id AS id, p.NProduzione AS NProduzione, p.DataProduzione AS DataProduzione, p.pArticoliId AS pArticoliId, a.Descrizione1 AS Descrizione1, p.Qnt AS Qnt, a.Codice AS Codice, p.TipoDistinta AS TipoDistinta, p.CostoUnitario AS CostoUnitario, p.Note AS Note, p.Utente AS Utente, p.DataOperazione AS DataOperazione, p.Annullata AS Annullata, p.DataAnnullo AS DataAnnullo, p.UtenteAnnullo AS UtenteAnnullo, IF(p.Richiesta IS NULL, 0, 1) AS Nuova, a.Ean AS Ean, p.Stato AS Stato, p.DataConsegna AS DataConsegna, p.DataPronto AS DataPronto, p.UtentePronto AS UtentePronto, p.DocumentiRigheId AS DocumentiRigheId, p.Versione AS Versione, o.DocumentiId AS DocumentiId, d.NDocumento AS NDocumento, d.DataDocumento AS DataDocumento, IF(u.id IS NULL, '''', TRIM(CONCAT(COALESCE(u.RagioneSociale, ''''), '' '', COALESCE(u.CognomeNome, '''')))) AS Cliente, CASE WHEN p.DocumentiRigheId IS NULL OR p.Annullata = 1 OR p.Stato = 2 THEN '''' WHEN o.id IS NULL OR d.id IS NULL THEN ''RIGA_TOLTA'' WHEN d.StatiId = 3 THEN ''ORDINE_ANNULLATO'' WHEN o.ArticoliId <> p.pArticoliId THEN ''ARTICOLO_CAMBIATO'' WHEN o.Qnt < p.Qnt THEN ''MENO_PEZZI'' ELSE '''' END AS OrdineAvviso FROM produzione p JOIN articoli a ON p.pArticoliId = a.id LEFT JOIN documentirighe o ON o.id = p.DocumentiRigheId LEFT JOIN documenti d ON d.id = o.DocumentiId LEFT JOIN utenti u ON u.id = d.UtentiId', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'CREATE OR REPLACE VIEW vproduzione_lavori_righe AS SELECT r.id AS id, r.ProduzioneId AS ProduzioneId, r.ArticoliId AS ArticoliId, a.Codice AS Codice, a.Descrizione1 AS Descrizione, a.UmId AS UmId, r.Qnt AS Qnt, r.QntUnitaria AS QntUnitaria, r.QntImpegnata AS QntImpegnata, r.Note AS Note, CAST(CASE WHEN c.CostoValorizzazione > 0 THEN c.CostoValorizzazione WHEN a.PrezzoAcquisto > 0 THEN a.PrezzoAcquisto ELSE 0 END AS DECIMAL(20,8)) AS CostoUnitario, IF(p.Annullata = 0 AND p.Stato < 2, 1, 0) AS Aperto, CAST(CAST(COALESCE(g.Giacenza, 0) AS DECIMAL(24,5)) - GREATEST(CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(24,5)) - r.QntImpegnata, COALESCE((SELECT SUM(x.QntImpegnata) FROM produzione_righe x WHERE x.ArticoliId = r.ArticoliId AND x.ProduzioneId <> r.ProduzioneId), 0)) AS DECIMAL(24,5)) AS Disponibile, IF(p.Annullata = 0 AND p.Stato < 2, GREATEST(0, CAST(r.Qnt AS DECIMAL(24,5)) - CAST(CAST(COALESCE(g.Giacenza, 0) AS DECIMAL(24,5)) - GREATEST(CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(24,5)) - r.QntImpegnata, COALESCE((SELECT SUM(x.QntImpegnata) FROM produzione_righe x WHERE x.ArticoliId = r.ArticoliId AND x.ProduzioneId <> r.ProduzioneId), 0)) AS DECIMAL(24,5))), 0) AS Manca FROM produzione_righe r JOIN produzione p ON p.id = r.ProduzioneId LEFT JOIN articoli a ON a.id = r.ArticoliId LEFT JOIN articoli_costi c ON c.ArticoliId = r.ArticoliId LEFT JOIN articoli_giacenze g ON g.MagazziniId = 1 AND g.TCid = -1 AND g.ArticoliId = r.ArticoliId', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'CREATE OR REPLACE VIEW vproduzione_da_ordini AS SELECT r.id AS DocumentiRigheId, d.id AS DocumentiId, d.NDocumento AS NDocumento, d.DataDocumento AS DataDocumento, t.Descrizione AS TipoDocumento, d.StatiId AS StatiId, TRIM(CONCAT(COALESCE(u.RagioneSociale, ''''), '' '', COALESCE(u.CognomeNome, ''''))) AS Cliente, r.ArticoliId AS ArticoliId, a.Codice AS Codice, a.Descrizione1 AS Descrizione, k.TipoDistinta AS TipoDistinta, CAST(r.Qnt AS DECIMAL(24,5)) AS Qnt, CAST(COALESCE(r.QntEvasa, 0) AS DECIMAL(24,5)) AS QntEvasa, CAST(r.QntEvadibile AS DECIMAL(24,5)) AS QntEvadibile, COALESCE((SELECT SUM(p.Qnt) FROM produzione p WHERE p.DocumentiRigheId = r.id AND p.pArticoliId = r.ArticoliId AND p.Annullata = 0 AND p.Stato < 2), 0) AS InLavorazione, CAST(GREATEST(0, CAST(r.QntEvadibile AS DECIMAL(24,5)) - COALESCE((SELECT SUM(p.Qnt) FROM produzione p WHERE p.DocumentiRigheId = r.id AND p.pArticoliId = r.ArticoliId AND p.Annullata = 0 AND p.Stato < 2), 0) - GREATEST(0, COALESCE((SELECT SUM(p.Qnt) FROM produzione p WHERE p.DocumentiRigheId = r.id AND p.pArticoliId = r.ArticoliId AND p.Annullata = 0 AND p.Stato = 2), 0) - CAST(COALESCE(r.QntEvasa, 0) AS DECIMAL(24,5)))) AS DECIMAL(24,5)) AS DaProdurre, CAST(COALESCE(g.Giacenza, 0) AS DECIMAL(24,5)) AS Giacenza FROM articoli_padcom k JOIN articoli a ON a.id = k.articoliid JOIN documentirighe r ON r.ArticoliId = k.articoliid JOIN documenti d ON d.id = r.DocumentiId JOIN tipodocumenti t ON t.id = d.TipoDocumentiId LEFT JOIN utenti u ON u.id = d.UtentiId LEFT JOIN articoli_giacenze g ON g.MagazziniId = 1 AND g.TCid = -1 AND g.ArticoliId = r.ArticoliId WHERE k.TipoDistinta IN (''K'', ''A'') AND t.ImpegnaQnt = 1 AND r.QntEvadibile > 0 AND COALESCE(d.StatiId, 0) NOT IN (3, 4, 5) AND COALESCE(NULLIF(r.MagazziniId, 0), 1) = 1 AND COALESCE(r.TCid, -1) <= 0 AND NOT EXISTS (SELECT 1 FROM articoli_tagliecolori z WHERE z.ArticoliId = r.ArticoliId)', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'CREATE OR REPLACE VIEW vproduzione_seriali AS SELECT s.id AS id, s.ProduzioneId AS ProduzioneId, s.ArticoliId AS ArticoliId, a.Codice AS Codice, s.Seriale AS Seriale, a.Descrizione1 AS Descrizione, IF(s.ArticoliId = p.pArticoliId, 1, 0) AS Prodotto, p.NProduzione AS NProduzione, p.DataProduzione AS DataProduzione, p.DataPronto AS DataPronto, p.Stato AS Stato, p.pArticoliId AS ProdottoId, k.Codice AS ProdottoCodice, k.Descrizione1 AS ProdottoDescrizione, o.DocumentiId AS DocumentiId, d.NDocumento AS NDocumento, d.DataDocumento AS DataDocumento, IF(u.id IS NULL, '''', TRIM(CONCAT(COALESCE(u.RagioneSociale, ''''), '' '', COALESCE(u.CognomeNome, '''')))) AS Cliente FROM produzione_seriali s JOIN produzione p ON p.id = s.ProduzioneId LEFT JOIN articoli a ON a.id = s.ArticoliId LEFT JOIN articoli k ON k.id = p.pArticoliId LEFT JOIN documentirighe o ON o.id = p.DocumentiRigheId LEFT JOIN documenti d ON d.id = o.DocumentiId LEFT JOIN utenti u ON u.id = d.UtentiId WHERE p.Annullata = 0 AND (s.ArticoliId = p.pArticoliId OR EXISTS (SELECT 1 FROM produzione_righe r WHERE r.ProduzioneId = s.ProduzioneId AND r.ArticoliId = s.ArticoliId))', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- controllo finale
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'produzione' AND COLUMN_NAME IN ('id', 'NProduzione', 'DataProduzione', 'pArticoliId', 'Qnt', 'TipoDistinta', 'CostoUnitario', 'Note', 'Utente', 'DataOperazione', 'Annullata', 'DataAnnullo', 'UtenteAnnullo', 'Richiesta')) OR (TABLE_NAME = 'produzione_righe' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'pArticoliId', 'ArticoliId', 'Qnt', 'QntUnitaria', 'Note')) OR (TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Ean', 'Descrizione1', 'PrezzoAcquisto', 'UmId')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoValorizzazione')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('articoliid', 'TipoDistinta')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'Note')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'articoli_tagliecolori' AND COLUMN_NAME IN ('ArticoliId')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'NDocumento', 'DataDocumento', 'StatiId', 'UtentiId', 'TipoDocumentiId')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('id', 'DocumentiId', 'ArticoliId', 'Qnt', 'QntEvasa', 'QntEvadibile', 'MagazziniId', 'TCid')) OR (TABLE_NAME = 'produzione_seriali' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Seriale')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Descrizione', 'ImpegnaQnt')) OR (TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('id', 'RagioneSociale', 'CognomeNome'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('produzione', 'produzione_righe', 'produzione_seriali', 'articoli_giacenze') AND ENGINE = 'InnoDB');
SET @ks_dist = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND COLUMN_NAME IN ('pArticoliId', 'ArticoliId', 'CostoRiga'));
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '2' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''));
SET @ks_i = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND INDEX_NAME = 'idx_DocumentiRigheId');
SET @ks_vn = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova,Ean,Stato,DataConsegna,DataPronto,UtentePronto,DocumentiRigheId,Versione,DocumentiId,NDocumento,DataDocumento,Cliente,OrdineAvviso', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_lavori_righe') = 'id,ProduzioneId,ArticoliId,Codice,Descrizione,UmId,Qnt,QntUnitaria,QntImpegnata,Note,CostoUnitario,Aperto,Disponibile,Manca', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_da_ordini') = 'DocumentiRigheId,DocumentiId,NDocumento,DataDocumento,TipoDocumento,StatiId,Cliente,ArticoliId,Codice,Descrizione,TipoDistinta,Qnt,QntEvasa,QntEvadibile,InLavorazione,DaProdurre,Giacenza', 1, 0);
SET @ks_vo = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova', 1, 0);
SET @ks_vx = (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vproduzione_lavori_righe', 'vproduzione_da_ordini'));
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli', 'ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneLavoroSalva|9c099345805648e4c313721eb1af346e9a1a885ce465f555e1d5508af62f07e9|7119af4ef6965f25700d3ca2c7cb8d25423b7f5a02f00f07bb286e2b7e513644', 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|3592d21c686e6149ccbf9b2bd24510f3c937780073f0eded1478a3410440ecec', 'ProduzioneLavoroAnnulla|9004da670c2dfdfdc8e67fc99a920642a21a0582fc81e4b102e60ad27c7b6052|a4fb25496f6cd74f995826cc6306ad0613341f6f3c5d59008df622a4c25ae1c5', 'ProduzioneSerialeAggiungi|71d26fa472c7f580c06b1949b54556129d81ae467d81e59fd266cc60a0247c67|871881cc2b3f337592b7272d725e1c0af0b28ea59370774ae87da07a0c7bd648', 'ProduzioneSerialeTogli|974fb8870c04c8efc6e19fab9b647d0f3dfeb3bbfade4d05d22f32cf55e4fdb9|49fd1a791299f55b915e15cc61ff1de65cb0a6adddc98a9cb3f1d56b7e93a576', 'ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|f159ab4b69e4dae88f46dcd54ab1aabdff9974452dd2f0cb3284266066c370ca', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|94142ef88c5f34b3d6aa413ea2564d3a827232f19c40db6b55639ef5d7972ee6')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|680c14ffcebc0a23e28306a2b1462e09aa13440c5758a06d8886521f01213030');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|eefc03589bcdee1319915ff1ca2b07ea794b5c219093b8ecf768502b0847c089', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|a81ad5e5f9b2775bb438cdcc29882271ff5caa358e4f5923b3e388e8b10cfe24')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|94296d79abb77352efaf8ddbd6b7f16330ebadc228c4d84eca82c3cdaaa09bb7');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla', 'ArticoloInDocumenti'));
SET @ks_si = IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_ProduzioneId') = 'produzioneid/1/-', 1, 0) + IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_Seriale') = 'seriale/1/-', 1, 0);
SET @ks_vs = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale,Descrizione,Prodotto,NProduzione,DataProduzione,DataPronto,Stato,ProdottoId,ProdottoCodice,ProdottoDescrizione,DocumentiId,NDocumento,DataDocumento,Cliente', 1, 0);
SET @ks_vt = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale', 1, 0);
SET @ks_sp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newproduzione_seriali', 'Modproduzione_seriali', 'Delproduzione_seriali'));
SET @ks_tp = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.EVENT_OBJECT_TABLE IN ('produzione', 'produzione_righe', 'produzione_seriali'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 66 AND @ks_eng = 4 AND @ks_dist = 3 AND (SUBSTRING(@ks_c, 1, 1) = 0 OR SUBSTRING(@ks_g, 1, 1) = 1) AND (SUBSTRING(@ks_c, 2, 1) = 0 OR SUBSTRING(@ks_g, 2, 1) = 1) AND (SUBSTRING(@ks_c, 3, 1) = 0 OR SUBSTRING(@ks_g, 3, 1) = 1) AND (SUBSTRING(@ks_c, 4, 1) = 0 OR SUBSTRING(@ks_g, 4, 1) = 1) AND (SUBSTRING(@ks_c, 5, 1) = 0 OR SUBSTRING(@ks_g, 5, 1) = 1) AND (SUBSTRING(@ks_c, 6, 1) = 0 OR SUBSTRING(@ks_g, 6, 1) = 1) AND (SUBSTRING(@ks_c, 7, 1) = 0 OR SUBSTRING(@ks_g, 7, 1) = 1) AND @ks_tp = 0 AND (@ks_vo = 1 OR @ks_vn = 3 OR @ks_vx > 0) AND @ks_vs + @ks_vt = 1 AND @ks_r3 = 3 AND @ks_ro + @ks_rn >= 3, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_g = '1111111' AND @ks_i = 1 AND @ks_vn = 3 AND @ks_si = 2 AND @ks_vs = 1, 'PRODUZIONE_LAVORI_DB_FORWARD_OK', 'STOP: schema non completo') AS Esito, @ks_g AS ColonneNuoveGiuste, @ks_i AS IndiceNuovo, @ks_vn AS VisteNuove_su_3, @ks_si AS IndiciSeriali_su_2, @ks_vs AS VistaSerialiNuova;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261226_PRODUZIONE_LAVORI_DB_1B_routine.sql

```sql
-- GESTIONALE-PRODUZIONE-SERIALI-1A (routine): crea ProduzioneLavoroSalva, ProduzioneLavoroPronto, ProduzioneLavoroAnnulla, ProduzioneSerialeAggiungi e ProduzioneSerialeTogli; toglie le tre del 2010 dei numeri di serie; aggiorna ProduzioneSalva, ProduzioneAnnulla e ArticoloInDocumenti.
-- Nessuna istruzione USE, nessun DEFINER. Da eseguire DOPO il forward. Ripetibile. Esito atteso: PRODUZIONE_LAVORI_DB_ROUTINE_OK.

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
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'produzione' AND COLUMN_NAME IN ('id', 'NProduzione', 'DataProduzione', 'pArticoliId', 'Qnt', 'TipoDistinta', 'CostoUnitario', 'Note', 'Utente', 'DataOperazione', 'Annullata', 'DataAnnullo', 'UtenteAnnullo', 'Richiesta')) OR (TABLE_NAME = 'produzione_righe' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'pArticoliId', 'ArticoliId', 'Qnt', 'QntUnitaria', 'Note')) OR (TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Ean', 'Descrizione1', 'PrezzoAcquisto', 'UmId')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoValorizzazione')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('articoliid', 'TipoDistinta')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'Note')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'articoli_tagliecolori' AND COLUMN_NAME IN ('ArticoliId')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'NDocumento', 'DataDocumento', 'StatiId', 'UtentiId', 'TipoDocumentiId')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('id', 'DocumentiId', 'ArticoliId', 'Qnt', 'QntEvasa', 'QntEvadibile', 'MagazziniId', 'TCid')) OR (TABLE_NAME = 'produzione_seriali' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Seriale')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Descrizione', 'ImpegnaQnt')) OR (TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('id', 'RagioneSociale', 'CognomeNome'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('produzione', 'produzione_righe', 'produzione_seriali', 'articoli_giacenze') AND ENGINE = 'InnoDB');
SET @ks_dist = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND COLUMN_NAME IN ('pArticoliId', 'ArticoliId', 'CostoRiga'));
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '2' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''));
SET @ks_i = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND INDEX_NAME = 'idx_DocumentiRigheId');
SET @ks_vn = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova,Ean,Stato,DataConsegna,DataPronto,UtentePronto,DocumentiRigheId,Versione,DocumentiId,NDocumento,DataDocumento,Cliente,OrdineAvviso', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_lavori_righe') = 'id,ProduzioneId,ArticoliId,Codice,Descrizione,UmId,Qnt,QntUnitaria,QntImpegnata,Note,CostoUnitario,Aperto,Disponibile,Manca', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_da_ordini') = 'DocumentiRigheId,DocumentiId,NDocumento,DataDocumento,TipoDocumento,StatiId,Cliente,ArticoliId,Codice,Descrizione,TipoDistinta,Qnt,QntEvasa,QntEvadibile,InLavorazione,DaProdurre,Giacenza', 1, 0);
SET @ks_vo = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova', 1, 0);
SET @ks_vx = (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vproduzione_lavori_righe', 'vproduzione_da_ordini'));
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli', 'ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneLavoroSalva|9c099345805648e4c313721eb1af346e9a1a885ce465f555e1d5508af62f07e9|7119af4ef6965f25700d3ca2c7cb8d25423b7f5a02f00f07bb286e2b7e513644', 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|3592d21c686e6149ccbf9b2bd24510f3c937780073f0eded1478a3410440ecec', 'ProduzioneLavoroAnnulla|9004da670c2dfdfdc8e67fc99a920642a21a0582fc81e4b102e60ad27c7b6052|a4fb25496f6cd74f995826cc6306ad0613341f6f3c5d59008df622a4c25ae1c5', 'ProduzioneSerialeAggiungi|71d26fa472c7f580c06b1949b54556129d81ae467d81e59fd266cc60a0247c67|871881cc2b3f337592b7272d725e1c0af0b28ea59370774ae87da07a0c7bd648', 'ProduzioneSerialeTogli|974fb8870c04c8efc6e19fab9b647d0f3dfeb3bbfade4d05d22f32cf55e4fdb9|49fd1a791299f55b915e15cc61ff1de65cb0a6adddc98a9cb3f1d56b7e93a576', 'ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|f159ab4b69e4dae88f46dcd54ab1aabdff9974452dd2f0cb3284266066c370ca', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|94142ef88c5f34b3d6aa413ea2564d3a827232f19c40db6b55639ef5d7972ee6')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|680c14ffcebc0a23e28306a2b1462e09aa13440c5758a06d8886521f01213030');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|eefc03589bcdee1319915ff1ca2b07ea794b5c219093b8ecf768502b0847c089', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|a81ad5e5f9b2775bb438cdcc29882271ff5caa358e4f5923b3e388e8b10cfe24')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|94296d79abb77352efaf8ddbd6b7f16330ebadc228c4d84eca82c3cdaaa09bb7');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla', 'ArticoloInDocumenti'));
SET @ks_si = IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_ProduzioneId') = 'produzioneid/1/-', 1, 0) + IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_Seriale') = 'seriale/1/-', 1, 0);
SET @ks_vs = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale,Descrizione,Prodotto,NProduzione,DataProduzione,DataPronto,Stato,ProdottoId,ProdottoCodice,ProdottoDescrizione,DocumentiId,NDocumento,DataDocumento,Cliente', 1, 0);
SET @ks_vt = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale', 1, 0);
SET @ks_sp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newproduzione_seriali', 'Modproduzione_seriali', 'Delproduzione_seriali'));
SET @ks_tp = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.EVENT_OBJECT_TABLE IN ('produzione', 'produzione_righe', 'produzione_seriali'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 66 AND @ks_eng = 4 AND @ks_dist = 3 AND (SUBSTRING(@ks_c, 1, 1) = 0 OR SUBSTRING(@ks_g, 1, 1) = 1) AND (SUBSTRING(@ks_c, 2, 1) = 0 OR SUBSTRING(@ks_g, 2, 1) = 1) AND (SUBSTRING(@ks_c, 3, 1) = 0 OR SUBSTRING(@ks_g, 3, 1) = 1) AND (SUBSTRING(@ks_c, 4, 1) = 0 OR SUBSTRING(@ks_g, 4, 1) = 1) AND (SUBSTRING(@ks_c, 5, 1) = 0 OR SUBSTRING(@ks_g, 5, 1) = 1) AND (SUBSTRING(@ks_c, 6, 1) = 0 OR SUBSTRING(@ks_g, 6, 1) = 1) AND (SUBSTRING(@ks_c, 7, 1) = 0 OR SUBSTRING(@ks_g, 7, 1) = 1) AND @ks_tp = 0 AND (@ks_vo = 1 OR @ks_vn = 3 OR @ks_vx > 0) AND @ks_vs + @ks_vt = 1 AND @ks_r3 = 3 AND @ks_ro + @ks_rn >= 3, 1, 0);
SET @ks_pre = IF(@ks_pre = 1 AND @ks_g = '1111111' AND @ks_i = 1 AND @ks_vn = 3 AND @ks_si = 2 AND @ks_vs = 1, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;
SET @ks_sql_mode_prima = @@session.sql_mode;
SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';

DROP PROCEDURE IF EXISTS ArticoloInDocumenti;
DELIMITER $$
CREATE PROCEDURE ArticoloInDocumenti(IN parArticoliId int)
BEGIN
  if pararticoliId=0 then
    begin
      SELECT DISTINCT
        tipodocumenti.Descrizione AS TipoDoc
        ,case when u.clienti=1 then documenti.NDocumento else documenti.NProtocollo end as NDocumento
        ,CASE WHEN u.clienti=1 THEN documenti.DataDocumento ELSE documenti.DataProtocollo END AS DataDocumento
        ,CONCAT(utenti.RagioneSociale,' ',IFNULL(utenti.CognomeNome,'')) AS Utente
        ,documentipie.TotaleDocumento
      FROM
        documenti
        INNER JOIN documentirighe ON documentirighe.DocumentiId=documenti.id
        INNER JOIN documentipie ON documentipie.documentiid=documenti.id
        INNER JOIN tipodocumenti ON tipodocumenti.id=documenti.TipoDocumentiId
        INNER JOIN utenti ON utenti.id=documenti.utentiid
        inner join utentitipo U on utenti.UtentiTipoId=U.id
      ORDER BY documenti.datadocumento DESC,documenti.ndocumento,documenti.TipoDocumentiId;
    end;
  else
    BEGIN
      SELECT x.TipoDoc, x.Segno, x.Qnt, x.Evasa, x.Evadibile, x.NDocumento, x.DataDocumento, x.Utente, x.prezzo, x.sc1, x.sc2, x.sc3, x.iva
        FROM (
          SELECT tipodocumenti.Descrizione AS TipoDoc,
                 CASE WHEN tipodocumenti.Segno < 0 THEN 'Scarico' WHEN tipodocumenti.Segno > 0 THEN 'Carico' ELSE 'No Mov.' END AS Segno,
                 CASE WHEN tipodocumenti.Segno <> 0 THEN documentirighe.Qnt * tipodocumenti.Segno ELSE documentirighe.Qnt END AS Qnt,
                 documentirighe.QntEvasa AS Evasa, documentirighe.QntEvadibile AS Evadibile,
                 CASE WHEN u.clienti = 1 THEN documenti.NDocumento ELSE documenti.NProtocollo END AS NDocumento,
                 CASE WHEN u.clienti = 1 THEN documenti.DataDocumento ELSE documenti.DataProtocollo END AS DataDocumento,
                 CONCAT(utenti.RagioneSociale, ' ', IFNULL(utenti.CognomeNome, '')) AS Utente,
                 documentirighe.prezzo AS prezzo, documentirighe.sc1 AS sc1, documentirighe.sc2 AS sc2, documentirighe.sc3 AS sc3, documentirighe.iva AS iva,
                 documenti.DataDocumento AS OrdineData, documenti.NDocumento AS OrdineNumero, documenti.TipoDocumentiId AS OrdineTipo
            FROM documenti
                 INNER JOIN documentirighe ON documentirighe.DocumentiId = documenti.id
                 INNER JOIN documentipie ON documentipie.DocumentiId = documenti.id
                 INNER JOIN tipodocumenti ON tipodocumenti.id = documenti.TipoDocumentiId
                 INNER JOIN utenti ON utenti.id = documenti.UtentiId
                 INNER JOIN utentitipo u ON utenti.UtentiTipoId = u.id
           WHERE documentirighe.ArticoliId = parArticoliId
          UNION ALL
          SELECT CONVERT('Produzione' USING utf8mb4) COLLATE utf8mb4_0900_ai_ci, 'Carico', p.Qnt, 0, 0, CONVERT(p.NProduzione USING utf8mb4) COLLATE utf8mb4_0900_ai_ci, COALESCE(p.DataPronto, p.DataProduzione), CONVERT('Prodotto in casa' USING utf8mb4) COLLATE utf8mb4_0900_ai_ci,
                 NULL, NULL, NULL, NULL, NULL, COALESCE(p.DataPronto, p.DataProduzione), p.NProduzione, 0
            FROM produzione p WHERE p.pArticoliId = parArticoliId AND p.Richiesta IS NOT NULL AND p.Annullata = 0 AND p.Stato = 2
          UNION ALL
          SELECT CONVERT('Produzione' USING utf8mb4) COLLATE utf8mb4_0900_ai_ci, 'Scarico', -r.Qnt, 0, 0, CONVERT(p.NProduzione USING utf8mb4) COLLATE utf8mb4_0900_ai_ci, COALESCE(p.DataPronto, p.DataProduzione), CONVERT(CONCAT('Usato per ', COALESCE(a.Codice, '')) USING utf8mb4) COLLATE utf8mb4_0900_ai_ci,
                 NULL, NULL, NULL, NULL, NULL, COALESCE(p.DataPronto, p.DataProduzione), p.NProduzione, 0
            FROM produzione_righe r INNER JOIN produzione p ON p.id = r.ProduzioneId LEFT JOIN articoli a ON a.id = p.pArticoliId
           WHERE r.ArticoliId = parArticoliId AND p.Richiesta IS NOT NULL AND p.Annullata = 0 AND p.Stato = 2
        ) x
       ORDER BY x.OrdineData DESC, x.OrdineNumero, x.OrdineTipo;
    END;
  end if;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS ProduzioneLavoroSalva;
DELIMITER $$
CREATE PROCEDURE ProduzioneLavoroSalva(IN parId int, IN parArticoliId int, IN parQnt decimal(15,3), IN parStato tinyint, IN parDataConsegna date, IN parDocumentiRigheId int, IN parNote varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parRighe text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parImpronta varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parRichiesta char(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parVersione int, IN parUtente varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProsegui tinyint, OUT parRetVal int)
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
  DECLARE vRipetuta INT DEFAULT 0;
  DECLARE vTipo CHAR(1) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vImpronta VARCHAR(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vNumero INT DEFAULT 0;
  DECLARE vNuove JSON DEFAULT NULL;
  DECLARE vVecchie JSON DEFAULT NULL;
  DECLARE vPrima JSON DEFAULT NULL;
  DECLARE vDopo JSON DEFAULT NULL;
  DECLARE vE1 INT DEFAULT 0;
  DECLARE vE2 INT DEFAULT 0;
  DECLARE vE3 INT DEFAULT 0;
  DECLARE vE4 INT DEFAULT 0;
  DECLARE vMassimo DECIMAL(40,6) DEFAULT 0;
  DECLARE vResto DECIMAL(24,5) DEFAULT 0;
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
  IF parQnt IS NULL OR parQnt <= 0 OR parQnt > 99999 OR parQnt <> ROUND(parQnt, 2) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_QUANTITA_NON_VALIDA';
  END IF;
  IF parStato IS NULL OR parStato NOT IN (0, 1) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_STATO_NON_VALIDO';
  END IF;
  IF COALESCE(parId, 0) = 0 AND (parRichiesta IS NULL OR CHAR_LENGTH(parRichiesta) <> 36) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RICHIESTA_NON_VALIDA';
  END IF;
  IF parArticoliId IS NULL OR NOT EXISTS (SELECT 1 FROM articoli a WHERE a.id = parArticoliId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_ARTICOLO_INESISTENTE';
  END IF;
  IF parRighe IS NOT NULL AND COALESCE(JSON_VALID(parRighe), 0) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIGHE_NON_VALIDE';
  END IF;
  IF parRighe IS NOT NULL AND JSON_TYPE(CAST(parRighe AS JSON)) <> 'ARRAY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIGHE_NON_VALIDE';
  END IF;
  IF COALESCE(GET_LOCK(vBlocco, 10), 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_OCCUPATA_RIPROVARE';
  END IF;
  SET vPreso = 1;
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET vTrn = 1;
  IF COALESCE(parId, 0) > 0 THEN
    SET vId = parId;
  ELSE
    SELECT MAX(p.id) INTO vId FROM produzione p WHERE p.Richiesta = parRichiesta;
    SET vRipetuta = IF(vId IS NULL, 0, 1);
  END IF;
  IF vId IS NOT NULL THEN
    SELECT MAX(p.pArticoliId), COALESCE(MAX(p.Qnt), 0), COALESCE(MAX(p.Annullata), 0), COALESCE(MAX(p.Stato), 2), COALESCE(MAX(p.Versione), 0)
      INTO vProdotto, vQnt, vAnnullata, vStato, vVersione FROM produzione p WHERE p.id = vId FOR UPDATE;
    IF vProdotto IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_INESISTENTE';
    END IF;
    IF vAnnullata <> 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_GIA_ANNULLATA';
    END IF;
    IF vStato = 2 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_GIA_PRONTO';
    END IF;
    IF vRipetuta = 1 AND vVersione <> 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_LAVORO_CAMBIATO';
    END IF;
    IF vRipetuta = 0 AND vVersione <> COALESCE(parVersione, -1) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_LAVORO_CAMBIATO';
    END IF;
    IF vProdotto <> parArticoliId THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RICHIESTA_GIA_USATA';
    END IF;
  ELSE
    SELECT MAX(k.TipoDistinta) INTO vTipo FROM articoli_padcom k WHERE k.articoliid = parArticoliId;
    IF vTipo IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_SENZA_DISTINTA';
    END IF;
    IF vTipo NOT IN ('K', 'A') THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_DISTINTA_SOLO_COSTO';
    END IF;
    IF COALESCE(parDocumentiRigheId, 0) > 0 THEN
      IF NOT EXISTS (SELECT 1 FROM documentirighe r WHERE r.id = parDocumentiRigheId AND r.ArticoliId = parArticoliId) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_ORDINE_NON_VALIDO';
      END IF;
      SELECT COALESCE(MAX(v.DaProdurre), 0) INTO vResto FROM vproduzione_da_ordini v WHERE v.DocumentiRigheId = parDocumentiRigheId;
      IF vResto < parQnt AND COALESCE(parProsegui, 0) <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIGA_GIA_COPERTA';
      END IF;
    END IF;
  END IF;
  IF parRighe IS NOT NULL THEN
    SET vNuove = CAST(parRighe AS JSON);
  ELSEIF vId IS NOT NULL THEN
    SELECT JSON_ARRAYAGG(JSON_OBJECT('Pos', r.id, 'ArticoliId', r.ArticoliId, 'Qnt', r.QntUnitaria, 'Note', r.Note)) INTO vNuove FROM produzione_righe r WHERE r.ProduzioneId = vId;
  ELSE
    SELECT CONCAT_WS('|', COUNT(*), COALESCE(MAX(d.id), 0), COALESCE(SUM(d.id), 0), vTipo) INTO vImpronta FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId;
    IF COALESCE(CAST(parImpronta AS BINARY) <> CAST(vImpronta AS BINARY), 1) = 1 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_DISTINTA_CAMBIATA';
    END IF;
    SELECT JSON_ARRAYAGG(JSON_OBJECT('Pos', t.Pos, 'ArticoliId', t.ArticoliId, 'Qnt', t.Qnt, 'Note', t.Note)) INTO vNuove
      FROM (SELECT MIN(d.id) AS Pos, d.ArticoliId AS ArticoliId, SUM(CAST(d.Qnt AS DECIMAL(15,3))) AS Qnt, MAX(d.Note) AS Note FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId AND d.ArticoliId > 0 GROUP BY d.ArticoliId) t;
  END IF;
  IF vNuove IS NULL OR JSON_LENGTH(vNuove) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_SENZA_COMPONENTI';
  END IF;
  IF JSON_LENGTH(vNuove) > 200 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_TROPPE_RIGHE';
  END IF;
  BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIGHE_NON_VALIDE';
    SELECT COALESCE(SUM(IF(j.ArticoliId IS NULL OR j.ArticoliId <= 0 OR j.ArticoliId > 2147483647 OR j.ArticoliId <> FLOOR(j.ArticoliId) OR j.Qnt IS NULL OR j.Qnt <= 0 OR j.Qnt <> ROUND(j.Qnt, 3) OR CHAR_LENGTH(COALESCE(j.Note, '')) > 200, 1, 0)), 0),
           COALESCE(SUM(IF(j.ArticoliId = parArticoliId, 1, 0)), 0), COALESCE(SUM(IF(NOT EXISTS (SELECT 1 FROM articoli a WHERE a.id = j.ArticoliId), 1, 0)), 0), COUNT(*) - COUNT(DISTINCT j.ArticoliId), COALESCE(MAX(j.Qnt), 0) * parQnt
      INTO vE1, vE2, vE3, vE4, vMassimo
      FROM JSON_TABLE(vNuove, '$[*]' COLUMNS (ArticoliId DECIMAL(30,10) PATH '$.ArticoliId' NULL ON EMPTY ERROR ON ERROR, Qnt DECIMAL(30,10) PATH '$.Qnt' NULL ON EMPTY ERROR ON ERROR, Note VARCHAR(1000) PATH '$.Note' NULL ON EMPTY ERROR ON ERROR)) j;
  END;
  IF vE1 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIGHE_NON_VALIDE';
  END IF;
  IF vE2 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_PRODOTTO_FRA_I_COMPONENTI';
  END IF;
  IF vE3 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_COMPONENTE_NON_VALIDO';
  END IF;
  IF vE4 > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_COMPONENTE_DOPPIO';
  END IF;
  IF vMassimo > 999999999 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_QUANTITA_NON_VALIDA';
  END IF;
  SELECT COALESCE(JSON_ARRAYAGG(JSON_OBJECT('a', r.ArticoliId, 'q', r.QntImpegnata)), JSON_ARRAY()) INTO vVecchie FROM produzione_righe r WHERE r.ProduzioneId = vId;
  SELECT JSON_ARRAYAGG(t.a) INTO vArt FROM (SELECT n.a FROM JSON_TABLE(vNuove, '$[*]' COLUMNS (a INT PATH '$.ArticoliId')) n UNION SELECT r.ArticoliId FROM produzione_righe r WHERE r.ProduzioneId = vId UNION SELECT parArticoliId) t;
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
  SELECT JSON_OBJECTAGG(g.ArticoliId, CONCAT(g.Giacenza, '/', COALESCE(g.Impegnata, 0))) INTO vPrima
    FROM articoli_giacenze g JOIN JSON_TABLE(vArt, '$[*]' COLUMNS (a INT PATH '$')) j ON j.a = g.ArticoliId WHERE g.MagazziniId = 1 AND g.TCid = -1;
  IF vId IS NULL THEN
    SELECT COALESCE(MAX(p.NProduzione), 0) + 1 INTO vNumero FROM produzione p WHERE p.DataProduzione >= MAKEDATE(YEAR(CURDATE()), 1) AND p.DataProduzione < MAKEDATE(YEAR(CURDATE()) + 1, 1);
    INSERT INTO produzione (NProduzione, DataProduzione, pArticoliId, Qnt, TipoDistinta, CostoUnitario, Note, Utente, DataOperazione, Annullata, Richiesta, Stato, DataConsegna, DocumentiRigheId, Versione)
    VALUES (vNumero, CURDATE(), parArticoliId, parQnt, vTipo, 0, NULLIF(TRIM(COALESCE(parNote, '')), ''), parUtente, NOW(), 0, parRichiesta, parStato, parDataConsegna, NULLIF(parDocumentiRigheId, 0), 0);
    SET vId = LAST_INSERT_ID();
  ELSE
    UPDATE produzione SET Qnt = parQnt, Note = NULLIF(TRIM(COALESCE(parNote, '')), ''), Stato = parStato, DataConsegna = parDataConsegna, Versione = Versione + IF(vRipetuta = 1, 0, 1) WHERE id = vId;
    DELETE FROM produzione_righe WHERE ProduzioneId = vId;
  END IF;
  INSERT INTO produzione_righe (ProduzioneId, pArticoliId, ArticoliId, Qnt, QntUnitaria, Note, QntImpegnata)
  SELECT vId, parArticoliId, j.ArticoliId, CAST(j.Qnt * parQnt AS DECIMAL(15,5)), j.Qnt, NULLIF(TRIM(COALESCE(j.Note, '')), ''), CAST(j.Qnt * parQnt AS DECIMAL(15,5))
    FROM JSON_TABLE(vNuove, '$[*]' COLUMNS (Riga FOR ORDINALITY, Pos INT PATH '$.Pos' NULL ON EMPTY, ArticoliId INT PATH '$.ArticoliId', Qnt DECIMAL(15,3) PATH '$.Qnt', Note VARCHAR(200) PATH '$.Note' NULL ON EMPTY)) j ORDER BY COALESCE(j.Pos, j.Riga);
  DELETE s FROM produzione_seriali s LEFT JOIN produzione_righe r ON r.ProduzioneId = s.ProduzioneId AND r.ArticoliId = s.ArticoliId
   WHERE s.ProduzioneId = vId AND s.ArticoliId <> parArticoliId AND r.id IS NULL;
  SELECT JSON_OBJECTAGG(g.ArticoliId, CONCAT(g.Giacenza, '/', COALESCE(g.Impegnata, 0))) INTO vDopo
    FROM articoli_giacenze g JOIN JSON_TABLE(vArt, '$[*]' COLUMNS (a INT PATH '$')) j ON j.a = g.ArticoliId WHERE g.MagazziniId = 1 AND g.TCid = -1;
  IF vPrima <> vDopo THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_DATABASE_NON_ALLINEATO';
  END IF;
  UPDATE articoli_giacenze g JOIN JSON_TABLE(vArt, '$[*]' COLUMNS (a INT PATH '$')) j ON j.a = g.ArticoliId
    LEFT JOIN JSON_TABLE(vVecchie, '$[*]' COLUMNS (a INT PATH '$.a', q DECIMAL(15,5) PATH '$.q')) v ON v.a = j.a LEFT JOIN produzione_righe r ON r.ProduzioneId = vId AND r.ArticoliId = j.a
     SET g.Impegnata = CAST(GREATEST(CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(24,5)) - COALESCE(v.q, 0), COALESCE((SELECT SUM(x.QntImpegnata) FROM produzione_righe x WHERE x.ArticoliId = j.a AND x.ProduzioneId <> vId), 0)) + COALESCE(r.QntImpegnata, 0) AS DECIMAL(24,5))
   WHERE g.MagazziniId = 1 AND g.TCid = -1 AND (v.a IS NOT NULL OR r.id IS NOT NULL);
  COMMIT;
  SET vTrn = 0;
  DO RELEASE_LOCK(vBlocco);
  SET vPreso = 0;
  SET parRetVal = vId;
END$$
DELIMITER ;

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
  UPDATE articoli_giacenze g JOIN produzione_righe r ON r.ArticoliId = g.ArticoliId
     SET g.Giacenza = CAST(CAST(g.Giacenza AS DECIMAL(24,5)) - r.Qnt AS DECIMAL(24,5)), g.Impegnata = CAST(GREATEST(CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(24,5)) - r.QntImpegnata, COALESCE((SELECT SUM(x.QntImpegnata) FROM produzione_righe x WHERE x.ArticoliId = r.ArticoliId AND x.ProduzioneId <> r.ProduzioneId), 0)) AS DECIMAL(24,5))
   WHERE r.ProduzioneId = parId AND g.MagazziniId = 1 AND g.TCid = -1;
  UPDATE articoli_giacenze g SET g.Giacenza = CAST(CAST(g.Giacenza AS DECIMAL(24,5)) + vQnt AS DECIMAL(24,5)) WHERE g.ArticoliId = vProdotto AND g.MagazziniId = 1 AND g.TCid = -1;
  UPDATE produzione_righe SET QntImpegnata = 0 WHERE ProduzioneId = parId;
  UPDATE produzione SET Stato = 2, DataPronto = CURDATE(), UtentePronto = parUtente, CostoUnitario = vCosto, Versione = Versione + 1 WHERE id = parId;
  COMMIT;
  SET vTrn = 0;
  DO RELEASE_LOCK(vBlocco);
  SET vPreso = 0;
  SET parRetVal = parId;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS ProduzioneLavoroAnnulla;
DELIMITER $$
CREATE PROCEDURE ProduzioneLavoroAnnulla(IN parId int, IN parVersione int, IN parUtente varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, OUT parRetVal int)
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
  UPDATE articoli_giacenze g JOIN produzione_righe r ON r.ArticoliId = g.ArticoliId
     SET g.Impegnata = CAST(GREATEST(CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(24,5)) - r.QntImpegnata, COALESCE((SELECT SUM(x.QntImpegnata) FROM produzione_righe x WHERE x.ArticoliId = r.ArticoliId AND x.ProduzioneId <> r.ProduzioneId), 0)) AS DECIMAL(24,5))
   WHERE r.ProduzioneId = parId AND g.MagazziniId = 1 AND g.TCid = -1;
  UPDATE produzione_righe SET QntImpegnata = 0 WHERE ProduzioneId = parId;
  UPDATE produzione SET Annullata = 1, DataAnnullo = NOW(), UtenteAnnullo = parUtente, Versione = Versione + 1 WHERE id = parId;
  COMMIT;
  SET vTrn = 0;
  DO RELEASE_LOCK(vBlocco);
  SET vPreso = 0;
  SET parRetVal = parId;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS ProduzioneSerialeAggiungi;
DELIMITER $$
CREATE PROCEDURE ProduzioneSerialeAggiungi(IN parProduzioneId int, IN parArticoliId int, IN parSeriale varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProsegui tinyint, OUT parRetVal int)
BEGIN
  DECLARE vBlocco VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64);
  DECLARE vPreso INT DEFAULT 0;
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vFine INT DEFAULT 0;
  DECLARE vProdotto INT DEFAULT NULL;
  DECLARE vQnt DECIMAL(15,3) DEFAULT 0;
  DECLARE vAnnullata INT DEFAULT 0;
  DECLARE vStato INT DEFAULT 0;
  DECLARE vVersione INT DEFAULT 0;
  DECLARE vSeriale VARCHAR(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT TRIM(COALESCE(parSeriale, ''));
  DECLARE vMassimo DECIMAL(24,5) DEFAULT NULL;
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
  IF vSeriale = '' OR CHAR_LENGTH(vSeriale) > 100 OR INSTR(vSeriale, '|') > 0 OR vSeriale REGEXP '[[:cntrl:]]' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_SERIALE_NON_VALIDO';
  END IF;
  IF COALESCE(GET_LOCK(vBlocco, 10), 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_OCCUPATA_RIPROVARE';
  END IF;
  SET vPreso = 1;
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET vTrn = 1;
  SELECT MAX(p.pArticoliId), COALESCE(MAX(p.Qnt), 0), COALESCE(MAX(p.Annullata), 0), COALESCE(MAX(p.Stato), 2), COALESCE(MAX(p.Versione), 0)
    INTO vProdotto, vQnt, vAnnullata, vStato, vVersione FROM produzione p WHERE p.id = parProduzioneId FOR UPDATE;
  IF vProdotto IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_INESISTENTE';
  END IF;
  IF vAnnullata <> 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_GIA_ANNULLATA';
  END IF;
  IF parArticoliId = vProdotto THEN
    SET vMassimo = vQnt;
  ELSE
    SELECT SUM(r.Qnt) INTO vMassimo FROM produzione_righe r WHERE r.ProduzioneId = parProduzioneId AND r.ArticoliId = parArticoliId;
  END IF;
  IF vMassimo IS NULL OR parArticoliId <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_SERIALE_ARTICOLO_ESTRANEO';
  END IF;
  IF EXISTS (SELECT 1 FROM produzione_seriali s WHERE s.ProduzioneId = parProduzioneId AND s.ArticoliId = parArticoliId AND s.Seriale = vSeriale) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_SERIALE_DOPPIO';
  END IF;
  IF (SELECT COUNT(*) FROM produzione_seriali s WHERE s.ProduzioneId = parProduzioneId AND s.ArticoliId = parArticoliId) >= CEIL(vMassimo) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_SERIALI_COMPLETI';
  END IF;
  IF COALESCE(parProsegui, 0) <> 1 AND EXISTS (SELECT 1 FROM vproduzione_seriali v WHERE v.Seriale = vSeriale AND v.ArticoliId = parArticoliId AND v.ProduzioneId <> parProduzioneId AND v.Prodotto = IF(parArticoliId = vProdotto, 1, 0)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_SERIALE_ALTROVE';
  END IF;
  INSERT INTO produzione_seriali (ProduzioneId, ArticoliId, Seriale) VALUES (parProduzioneId, parArticoliId, vSeriale);
  SET parRetVal = LAST_INSERT_ID();
  COMMIT;
  SET vTrn = 0;
  DO RELEASE_LOCK(vBlocco);
  SET vPreso = 0;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS ProduzioneSerialeTogli;
DELIMITER $$
CREATE PROCEDURE ProduzioneSerialeTogli(IN parId int, IN parProduzioneId int, OUT parRetVal int)
BEGIN
  DECLARE vBlocco VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64);
  DECLARE vPreso INT DEFAULT 0;
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vFine INT DEFAULT 0;
  DECLARE vProdotto INT DEFAULT NULL;
  DECLARE vQnt DECIMAL(15,3) DEFAULT 0;
  DECLARE vAnnullata INT DEFAULT 0;
  DECLARE vStato INT DEFAULT 0;
  DECLARE vVersione INT DEFAULT 0;
  DECLARE vTolti INT DEFAULT 0;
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
    INTO vProdotto, vQnt, vAnnullata, vStato, vVersione FROM produzione p WHERE p.id = parProduzioneId FOR UPDATE;
  IF vProdotto IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_INESISTENTE';
  END IF;
  IF vAnnullata <> 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_GIA_ANNULLATA';
  END IF;
  DELETE FROM produzione_seriali WHERE id = parId AND ProduzioneId = parProduzioneId;
  SET vTolti = ROW_COUNT();
  IF vTolti = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_SERIALE_GIA_TOLTO';
  END IF;
  COMMIT;
  SET vTrn = 0;
  DO RELEASE_LOCK(vBlocco);
  SET vPreso = 0;
  SET parRetVal = parId;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS ProduzioneSalva;
DELIMITER $$
CREATE PROCEDURE ProduzioneSalva(IN parArticoliId int, IN parQnt decimal(15,3), IN parImpronta varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parRichiesta char(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parUtente varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNote varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProsegui tinyint, OUT parRetVal int)
BEGIN
  DECLARE vBlocco VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64);
  DECLARE vPreso INT DEFAULT 0;
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vFine INT DEFAULT 0;
  DECLARE vArticolo INT DEFAULT 0;
  DECLARE vServe DECIMAL(24,5) DEFAULT 0;
  DECLARE vC INT DEFAULT 0;
  DECLARE vG DECIMAL(24,5) DEFAULT 0;
  DECLARE vI DECIMAL(24,5) DEFAULT 0;
  DECLARE vN INT DEFAULT 0;
  DECLARE vId INT DEFAULT NULL;
  DECLARE vVecchioArticolo INT DEFAULT NULL;
  DECLARE vVecchiaQnt DECIMAL(15,3) DEFAULT NULL;
  DECLARE vQnt DECIMAL(15,3) DEFAULT 0;
  DECLARE vTipo CHAR(1) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vImpronta VARCHAR(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vMassimo DECIMAL(40,6) DEFAULT 0;
  DECLARE vMancano INT DEFAULT 0;
  DECLARE vPrimaProdotto DECIMAL(24,5) DEFAULT 0;
  DECLARE vPrimaComponenti DECIMAL(30,5) DEFAULT 0;
  DECLARE vDopo DECIMAL(30,5) DEFAULT 0;
  DECLARE vNumero INT DEFAULT 0;
  DECLARE vCosto DECIMAL(15,5) DEFAULT 0;
  DECLARE vRighe CURSOR FOR
    SELECT t.ArticoliId, t.Serve FROM (
      SELECT d.ArticoliId AS ArticoliId, CAST(SUM(CAST(d.Qnt AS DECIMAL(15,3))) * parQnt AS DECIMAL(24,5)) AS Serve
        FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId AND d.ArticoliId > 0 AND d.Qnt > 0 GROUP BY d.ArticoliId
      UNION ALL SELECT parArticoliId, 0) t ORDER BY t.ArticoliId;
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
  IF parRichiesta IS NULL OR CHAR_LENGTH(parRichiesta) <> 36 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RICHIESTA_NON_VALIDA';
  END IF;
  IF parQnt IS NULL OR parQnt <= 0 OR parQnt > 99999 OR parQnt <> ROUND(parQnt, 2) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_QUANTITA_NON_VALIDA';
  END IF;
  IF parArticoliId IS NULL OR NOT EXISTS (SELECT 1 FROM articoli a WHERE a.id = parArticoliId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_ARTICOLO_INESISTENTE';
  END IF;
  SET vQnt = parQnt;
  IF COALESCE(GET_LOCK(vBlocco, 10), 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_OCCUPATA_RIPROVARE';
  END IF;
  SET vPreso = 1;
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET vTrn = 1;
  SELECT MAX(p.id), MAX(p.pArticoliId), MAX(p.Qnt) INTO vId, vVecchioArticolo, vVecchiaQnt FROM produzione p WHERE p.Richiesta = parRichiesta;
  IF vId IS NOT NULL THEN
    IF vVecchioArticolo <> parArticoliId OR vVecchiaQnt <> parQnt THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RICHIESTA_GIA_USATA';
    END IF;
  ELSE
    IF EXISTS (SELECT 1 FROM articoli_tagliecolori t WHERE t.ArticoliId = parArticoliId OR t.ArticoliId IN (SELECT d.ArticoliId FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId AND d.ArticoliId > 0))
       OR EXISTS (SELECT 1 FROM articoli_giacenze g WHERE g.TCid <> -1 AND (g.ArticoliId = parArticoliId OR g.ArticoliId IN (SELECT d.ArticoliId FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId AND d.ArticoliId > 0))) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_TAGLIE_E_COLORI_NON_GESTITI';
    END IF;
    SELECT MAX(p.TipoDistinta) INTO vTipo FROM articoli_padcom p WHERE p.articoliid = parArticoliId;
    IF vTipo IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_SENZA_DISTINTA';
    END IF;
    IF vTipo NOT IN ('K', 'A') THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_DISTINTA_SOLO_COSTO';
    END IF;
    SELECT CONCAT_WS('|', COUNT(*), COALESCE(MAX(d.id), 0), COALESCE(SUM(d.id), 0), vTipo) INTO vImpronta FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId;
    IF COALESCE(CAST(parImpronta AS BINARY) <> CAST(vImpronta AS BINARY), 1) = 1 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_DISTINTA_CAMBIATA';
    END IF;
    SELECT COUNT(DISTINCT d.ArticoliId), COALESCE(MAX(CAST(d.Qnt AS DECIMAL(15,3))), 0) * parQnt INTO vN, vMassimo
      FROM articoli_distinta d JOIN articoli a ON a.id = d.ArticoliId WHERE d.pArticoliId = parArticoliId AND d.ArticoliId > 0 AND d.Qnt > 0;
    IF vN = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_SENZA_COMPONENTI';
    END IF;
    IF vN <> (SELECT COUNT(*) FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId AND d.ArticoliId > 0) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_COMPONENTE_NON_VALIDO';
    END IF;
    IF vMassimo > 999999999 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_QUANTITA_NON_VALIDA';
    END IF;
    SET vFine = 0;
    OPEN vRighe;
    leggi: LOOP
      FETCH vRighe INTO vArticolo, vServe;
      IF vFine = 1 THEN
        LEAVE leggi;
      END IF;
      SELECT COUNT(*), COALESCE(MAX(CAST(g.Giacenza AS DECIMAL(24,5))), 0), COALESCE(MAX(CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(24,5))), 0) INTO vC, vG, vI
        FROM articoli_giacenze g WHERE g.MagazziniId = 1 AND g.ArticoliId = vArticolo AND g.TCid = -1 FOR UPDATE;
      IF vC = 0 THEN
        INSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, TCid) VALUES (1, vArticolo, 0, -1);
      END IF;
      IF vArticolo = parArticoliId THEN
        SET vPrimaProdotto = vG;
      ELSE
        SET vPrimaComponenti = vPrimaComponenti + vG;
        IF vG - vI < vServe THEN
          SET vMancano = vMancano + 1;
        END IF;
      END IF;
    END LOOP;
    CLOSE vRighe;
    IF vMancano > 0 AND COALESCE(parProsegui, 0) <> 1 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_COMPONENTI_MANCANTI';
    END IF;
    SELECT COALESCE(MAX(p.NProduzione), 0) + 1 INTO vNumero FROM produzione p WHERE p.DataProduzione >= MAKEDATE(YEAR(CURDATE()), 1) AND p.DataProduzione < MAKEDATE(YEAR(CURDATE()) + 1, 1);
    SELECT CAST(LEAST(ROUND(COALESCE(SUM(v.CostoRiga), 0), 5), 9999999999.99999) AS DECIMAL(15,5)) INTO vCosto FROM vdistintabaserighe v WHERE v.pArticoliId = parArticoliId;
    INSERT INTO produzione (NProduzione, DataProduzione, pArticoliId, Qnt, TipoDistinta, CostoUnitario, Note, Utente, DataOperazione, Annullata, Richiesta, Stato, DataPronto, UtentePronto)
    VALUES (vNumero, CURDATE(), parArticoliId, parQnt, vTipo, vCosto, NULLIF(TRIM(COALESCE(parNote, '')), ''), parUtente, NOW(), 0, parRichiesta, 2, CURDATE(), parUtente);
    SET vId = LAST_INSERT_ID();
    SELECT COALESCE(SUM(CAST(g.Giacenza AS DECIMAL(24,5))), 0) INTO vDopo FROM articoli_giacenze g WHERE g.MagazziniId = 1 AND g.TCid = -1 AND g.ArticoliId = parArticoliId;
    IF vDopo <> vPrimaProdotto THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_DATABASE_NON_ALLINEATO';
    END IF;
    INSERT INTO produzione_righe (ProduzioneId, pArticoliId, ArticoliId, Qnt, QntUnitaria, Note)
    SELECT vId, parArticoliId, d.ArticoliId, CAST(SUM(CAST(d.Qnt AS DECIMAL(15,3))) * parQnt AS DECIMAL(15,5)), SUM(CAST(d.Qnt AS DECIMAL(15,3))), MAX(d.Note)
      FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId AND d.ArticoliId > 0 AND d.Qnt > 0 GROUP BY d.ArticoliId ORDER BY MIN(d.id);
    SELECT COALESCE(SUM(CAST(g.Giacenza AS DECIMAL(24,5))), 0) INTO vDopo FROM articoli_giacenze g
     WHERE g.MagazziniId = 1 AND g.TCid = -1 AND g.ArticoliId IN (SELECT r.ArticoliId FROM produzione_righe r WHERE r.ProduzioneId = vId);
    IF vDopo <> vPrimaComponenti THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_DATABASE_NON_ALLINEATO';
    END IF;
    UPDATE articoli_giacenze g JOIN produzione_righe r ON r.ArticoliId = g.ArticoliId
       SET g.Giacenza = CAST(CAST(g.Giacenza AS DECIMAL(24,5)) - r.Qnt AS DECIMAL(24,5))
     WHERE r.ProduzioneId = vId AND g.MagazziniId = 1 AND g.TCid = -1;
    UPDATE articoli_giacenze g SET g.Giacenza = CAST(CAST(g.Giacenza AS DECIMAL(24,5)) + vQnt AS DECIMAL(24,5))
     WHERE g.ArticoliId = parArticoliId AND g.MagazziniId = 1 AND g.TCid = -1;
  END IF;
  COMMIT;
  SET vTrn = 0;
  DO RELEASE_LOCK(vBlocco);
  SET vPreso = 0;
  SET parRetVal = vId;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS ProduzioneAnnulla;
DELIMITER $$
CREATE PROCEDURE ProduzioneAnnulla(IN parId int, IN parUtente varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProsegui tinyint, OUT parRetVal int)
BEGIN
  DECLARE vBlocco VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64);
  DECLARE vPreso INT DEFAULT 0;
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vFine INT DEFAULT 0;
  DECLARE vArticolo INT DEFAULT 0;
  DECLARE vC INT DEFAULT 0;
  DECLARE vG DECIMAL(24,5) DEFAULT 0;
  DECLARE vI DECIMAL(24,5) DEFAULT 0;
  DECLARE vProdotto INT DEFAULT NULL;
  DECLARE vQnt DECIMAL(15,3) DEFAULT 0;
  DECLARE vAnnullata INT DEFAULT 0;
  DECLARE vNuova INT DEFAULT 0;
  DECLARE vStato INT DEFAULT 2;
  DECLARE vUscito INT DEFAULT 0;
  DECLARE vRighe CURSOR FOR
    SELECT t.ArticoliId FROM (SELECT r.ArticoliId AS ArticoliId FROM produzione_righe r WHERE r.ProduzioneId = parId UNION SELECT vProdotto) t ORDER BY t.ArticoliId;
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
  SELECT MAX(p.pArticoliId), COALESCE(MAX(p.Qnt), 0), COALESCE(MAX(p.Annullata), 0), COUNT(p.Richiesta), COALESCE(MAX(p.Stato), 2) INTO vProdotto, vQnt, vAnnullata, vNuova, vStato FROM produzione p WHERE p.id = parId FOR UPDATE;
  IF vProdotto IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_INESISTENTE';
  END IF;
  IF vNuova = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_VECCHIA_NON_ANNULLABILE';
  END IF;
  IF vAnnullata <> 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_GIA_ANNULLATA';
  END IF;
  IF vStato <> 2 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_LAVORO_APERTO';
  END IF;
  SET vFine = 0;
  OPEN vRighe;
  leggi: LOOP
    FETCH vRighe INTO vArticolo;
    IF vFine = 1 THEN
      LEAVE leggi;
    END IF;
    SELECT COUNT(*), COALESCE(MAX(CAST(g.Giacenza AS DECIMAL(24,5))), 0), COALESCE(MAX(CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(24,5))), 0) INTO vC, vG, vI
      FROM articoli_giacenze g WHERE g.MagazziniId = 1 AND g.ArticoliId = vArticolo AND g.TCid = -1 FOR UPDATE;
    IF vC = 0 THEN
      INSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, TCid) VALUES (1, vArticolo, 0, -1);
    END IF;
    IF vArticolo = vProdotto AND vG - vI < vQnt THEN
      SET vUscito = 1;
    END IF;
  END LOOP;
  CLOSE vRighe;
  IF vUscito = 1 AND COALESCE(parProsegui, 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_PRODOTTO_GIA_USCITO';
  END IF;
  UPDATE articoli_giacenze g JOIN produzione_righe r ON r.ArticoliId = g.ArticoliId
     SET g.Giacenza = CAST(CAST(g.Giacenza AS DECIMAL(24,5)) + r.Qnt AS DECIMAL(24,5))
   WHERE r.ProduzioneId = parId AND g.MagazziniId = 1 AND g.TCid = -1;
  UPDATE articoli_giacenze g SET g.Giacenza = CAST(CAST(g.Giacenza AS DECIMAL(24,5)) - vQnt AS DECIMAL(24,5))
   WHERE g.ArticoliId = vProdotto AND g.MagazziniId = 1 AND g.TCid = -1;
  UPDATE produzione SET Annullata = 1, DataAnnullo = NOW(), UtenteAnnullo = parUtente WHERE id = parId;
  COMMIT;
  SET vTrn = 0;
  DO RELEASE_LOCK(vBlocco);
  SET vPreso = 0;
  SET parRetVal = parId;
END$$
DELIMITER ;

-- via quelle del 2010, mai usate
DROP PROCEDURE IF EXISTS Newproduzione_seriali;
DROP PROCEDURE IF EXISTS Modproduzione_seriali;
DROP PROCEDURE IF EXISTS Delproduzione_seriali;

SET SESSION sql_mode = @ks_sql_mode_prima;
-- controllo finale
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'produzione' AND COLUMN_NAME IN ('id', 'NProduzione', 'DataProduzione', 'pArticoliId', 'Qnt', 'TipoDistinta', 'CostoUnitario', 'Note', 'Utente', 'DataOperazione', 'Annullata', 'DataAnnullo', 'UtenteAnnullo', 'Richiesta')) OR (TABLE_NAME = 'produzione_righe' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'pArticoliId', 'ArticoliId', 'Qnt', 'QntUnitaria', 'Note')) OR (TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Ean', 'Descrizione1', 'PrezzoAcquisto', 'UmId')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoValorizzazione')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('articoliid', 'TipoDistinta')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'Note')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'articoli_tagliecolori' AND COLUMN_NAME IN ('ArticoliId')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'NDocumento', 'DataDocumento', 'StatiId', 'UtentiId', 'TipoDocumentiId')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('id', 'DocumentiId', 'ArticoliId', 'Qnt', 'QntEvasa', 'QntEvadibile', 'MagazziniId', 'TCid')) OR (TABLE_NAME = 'produzione_seriali' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Seriale')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Descrizione', 'ImpegnaQnt')) OR (TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('id', 'RagioneSociale', 'CognomeNome'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('produzione', 'produzione_righe', 'produzione_seriali', 'articoli_giacenze') AND ENGINE = 'InnoDB');
SET @ks_dist = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND COLUMN_NAME IN ('pArticoliId', 'ArticoliId', 'CostoRiga'));
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '2' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''));
SET @ks_i = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND INDEX_NAME = 'idx_DocumentiRigheId');
SET @ks_vn = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova,Ean,Stato,DataConsegna,DataPronto,UtentePronto,DocumentiRigheId,Versione,DocumentiId,NDocumento,DataDocumento,Cliente,OrdineAvviso', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_lavori_righe') = 'id,ProduzioneId,ArticoliId,Codice,Descrizione,UmId,Qnt,QntUnitaria,QntImpegnata,Note,CostoUnitario,Aperto,Disponibile,Manca', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_da_ordini') = 'DocumentiRigheId,DocumentiId,NDocumento,DataDocumento,TipoDocumento,StatiId,Cliente,ArticoliId,Codice,Descrizione,TipoDistinta,Qnt,QntEvasa,QntEvadibile,InLavorazione,DaProdurre,Giacenza', 1, 0);
SET @ks_vo = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova', 1, 0);
SET @ks_vx = (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vproduzione_lavori_righe', 'vproduzione_da_ordini'));
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli', 'ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneLavoroSalva|9c099345805648e4c313721eb1af346e9a1a885ce465f555e1d5508af62f07e9|7119af4ef6965f25700d3ca2c7cb8d25423b7f5a02f00f07bb286e2b7e513644', 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|3592d21c686e6149ccbf9b2bd24510f3c937780073f0eded1478a3410440ecec', 'ProduzioneLavoroAnnulla|9004da670c2dfdfdc8e67fc99a920642a21a0582fc81e4b102e60ad27c7b6052|a4fb25496f6cd74f995826cc6306ad0613341f6f3c5d59008df622a4c25ae1c5', 'ProduzioneSerialeAggiungi|71d26fa472c7f580c06b1949b54556129d81ae467d81e59fd266cc60a0247c67|871881cc2b3f337592b7272d725e1c0af0b28ea59370774ae87da07a0c7bd648', 'ProduzioneSerialeTogli|974fb8870c04c8efc6e19fab9b647d0f3dfeb3bbfade4d05d22f32cf55e4fdb9|49fd1a791299f55b915e15cc61ff1de65cb0a6adddc98a9cb3f1d56b7e93a576', 'ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|f159ab4b69e4dae88f46dcd54ab1aabdff9974452dd2f0cb3284266066c370ca', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|94142ef88c5f34b3d6aa413ea2564d3a827232f19c40db6b55639ef5d7972ee6')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|680c14ffcebc0a23e28306a2b1462e09aa13440c5758a06d8886521f01213030');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|eefc03589bcdee1319915ff1ca2b07ea794b5c219093b8ecf768502b0847c089', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|a81ad5e5f9b2775bb438cdcc29882271ff5caa358e4f5923b3e388e8b10cfe24')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|94296d79abb77352efaf8ddbd6b7f16330ebadc228c4d84eca82c3cdaaa09bb7');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla', 'ArticoloInDocumenti'));
SET @ks_si = IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_ProduzioneId') = 'produzioneid/1/-', 1, 0) + IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_Seriale') = 'seriale/1/-', 1, 0);
SET @ks_vs = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale,Descrizione,Prodotto,NProduzione,DataProduzione,DataPronto,Stato,ProdottoId,ProdottoCodice,ProdottoDescrizione,DocumentiId,NDocumento,DataDocumento,Cliente', 1, 0);
SET @ks_vt = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale', 1, 0);
SET @ks_sp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newproduzione_seriali', 'Modproduzione_seriali', 'Delproduzione_seriali'));
SET @ks_tp = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.EVENT_OBJECT_TABLE IN ('produzione', 'produzione_righe', 'produzione_seriali'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 66 AND @ks_eng = 4 AND @ks_dist = 3 AND (SUBSTRING(@ks_c, 1, 1) = 0 OR SUBSTRING(@ks_g, 1, 1) = 1) AND (SUBSTRING(@ks_c, 2, 1) = 0 OR SUBSTRING(@ks_g, 2, 1) = 1) AND (SUBSTRING(@ks_c, 3, 1) = 0 OR SUBSTRING(@ks_g, 3, 1) = 1) AND (SUBSTRING(@ks_c, 4, 1) = 0 OR SUBSTRING(@ks_g, 4, 1) = 1) AND (SUBSTRING(@ks_c, 5, 1) = 0 OR SUBSTRING(@ks_g, 5, 1) = 1) AND (SUBSTRING(@ks_c, 6, 1) = 0 OR SUBSTRING(@ks_g, 6, 1) = 1) AND (SUBSTRING(@ks_c, 7, 1) = 0 OR SUBSTRING(@ks_g, 7, 1) = 1) AND @ks_tp = 0 AND (@ks_vo = 1 OR @ks_vn = 3 OR @ks_vx > 0) AND @ks_vs + @ks_vt = 1 AND @ks_r3 = 3 AND @ks_ro + @ks_rn >= 3, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_g = '1111111' AND @ks_i = 1 AND @ks_vn = 3 AND @ks_si = 2 AND @ks_vs = 1 AND @ks_rn = 8 AND @ks_sp = 0, 'PRODUZIONE_LAVORI_DB_ROUTINE_OK', 'STOP: routine non complete, rieseguire questo blocco') AS Esito, @ks_rn AS RoutineNuoveGiuste_su_8, @ks_sp AS RoutineSerialiVecchie;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261226_PRODUZIONE_LAVORI_DB_1B_verify.sql

```sql
-- GESTIONALE-PRODUZIONE-SERIALI-1A (verify, SOLA LETTURA). Esito atteso: PRODUZIONE_LAVORI_DB_VERIFY_OK.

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
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'produzione' AND COLUMN_NAME IN ('id', 'NProduzione', 'DataProduzione', 'pArticoliId', 'Qnt', 'TipoDistinta', 'CostoUnitario', 'Note', 'Utente', 'DataOperazione', 'Annullata', 'DataAnnullo', 'UtenteAnnullo', 'Richiesta')) OR (TABLE_NAME = 'produzione_righe' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'pArticoliId', 'ArticoliId', 'Qnt', 'QntUnitaria', 'Note')) OR (TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Ean', 'Descrizione1', 'PrezzoAcquisto', 'UmId')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoValorizzazione')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('articoliid', 'TipoDistinta')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'Note')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'articoli_tagliecolori' AND COLUMN_NAME IN ('ArticoliId')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'NDocumento', 'DataDocumento', 'StatiId', 'UtentiId', 'TipoDocumentiId')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('id', 'DocumentiId', 'ArticoliId', 'Qnt', 'QntEvasa', 'QntEvadibile', 'MagazziniId', 'TCid')) OR (TABLE_NAME = 'produzione_seriali' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Seriale')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Descrizione', 'ImpegnaQnt')) OR (TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('id', 'RagioneSociale', 'CognomeNome'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('produzione', 'produzione_righe', 'produzione_seriali', 'articoli_giacenze') AND ENGINE = 'InnoDB');
SET @ks_dist = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND COLUMN_NAME IN ('pArticoliId', 'ArticoliId', 'CostoRiga'));
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '2' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''));
SET @ks_i = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND INDEX_NAME = 'idx_DocumentiRigheId');
SET @ks_vn = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova,Ean,Stato,DataConsegna,DataPronto,UtentePronto,DocumentiRigheId,Versione,DocumentiId,NDocumento,DataDocumento,Cliente,OrdineAvviso', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_lavori_righe') = 'id,ProduzioneId,ArticoliId,Codice,Descrizione,UmId,Qnt,QntUnitaria,QntImpegnata,Note,CostoUnitario,Aperto,Disponibile,Manca', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_da_ordini') = 'DocumentiRigheId,DocumentiId,NDocumento,DataDocumento,TipoDocumento,StatiId,Cliente,ArticoliId,Codice,Descrizione,TipoDistinta,Qnt,QntEvasa,QntEvadibile,InLavorazione,DaProdurre,Giacenza', 1, 0);
SET @ks_vo = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova', 1, 0);
SET @ks_vx = (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vproduzione_lavori_righe', 'vproduzione_da_ordini'));
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli', 'ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneLavoroSalva|9c099345805648e4c313721eb1af346e9a1a885ce465f555e1d5508af62f07e9|7119af4ef6965f25700d3ca2c7cb8d25423b7f5a02f00f07bb286e2b7e513644', 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|3592d21c686e6149ccbf9b2bd24510f3c937780073f0eded1478a3410440ecec', 'ProduzioneLavoroAnnulla|9004da670c2dfdfdc8e67fc99a920642a21a0582fc81e4b102e60ad27c7b6052|a4fb25496f6cd74f995826cc6306ad0613341f6f3c5d59008df622a4c25ae1c5', 'ProduzioneSerialeAggiungi|71d26fa472c7f580c06b1949b54556129d81ae467d81e59fd266cc60a0247c67|871881cc2b3f337592b7272d725e1c0af0b28ea59370774ae87da07a0c7bd648', 'ProduzioneSerialeTogli|974fb8870c04c8efc6e19fab9b647d0f3dfeb3bbfade4d05d22f32cf55e4fdb9|49fd1a791299f55b915e15cc61ff1de65cb0a6adddc98a9cb3f1d56b7e93a576', 'ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|f159ab4b69e4dae88f46dcd54ab1aabdff9974452dd2f0cb3284266066c370ca', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|94142ef88c5f34b3d6aa413ea2564d3a827232f19c40db6b55639ef5d7972ee6')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|680c14ffcebc0a23e28306a2b1462e09aa13440c5758a06d8886521f01213030');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|eefc03589bcdee1319915ff1ca2b07ea794b5c219093b8ecf768502b0847c089', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|a81ad5e5f9b2775bb438cdcc29882271ff5caa358e4f5923b3e388e8b10cfe24')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|94296d79abb77352efaf8ddbd6b7f16330ebadc228c4d84eca82c3cdaaa09bb7');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla', 'ArticoloInDocumenti'));
SET @ks_si = IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_ProduzioneId') = 'produzioneid/1/-', 1, 0) + IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_Seriale') = 'seriale/1/-', 1, 0);
SET @ks_vs = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale,Descrizione,Prodotto,NProduzione,DataProduzione,DataPronto,Stato,ProdottoId,ProdottoCodice,ProdottoDescrizione,DocumentiId,NDocumento,DataDocumento,Cliente', 1, 0);
SET @ks_vt = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale', 1, 0);
SET @ks_sp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newproduzione_seriali', 'Modproduzione_seriali', 'Delproduzione_seriali'));
SET @ks_tp = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.EVENT_OBJECT_TABLE IN ('produzione', 'produzione_righe', 'produzione_seriali'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 66 AND @ks_eng = 4 AND @ks_dist = 3 AND (SUBSTRING(@ks_c, 1, 1) = 0 OR SUBSTRING(@ks_g, 1, 1) = 1) AND (SUBSTRING(@ks_c, 2, 1) = 0 OR SUBSTRING(@ks_g, 2, 1) = 1) AND (SUBSTRING(@ks_c, 3, 1) = 0 OR SUBSTRING(@ks_g, 3, 1) = 1) AND (SUBSTRING(@ks_c, 4, 1) = 0 OR SUBSTRING(@ks_g, 4, 1) = 1) AND (SUBSTRING(@ks_c, 5, 1) = 0 OR SUBSTRING(@ks_g, 5, 1) = 1) AND (SUBSTRING(@ks_c, 6, 1) = 0 OR SUBSTRING(@ks_g, 6, 1) = 1) AND (SUBSTRING(@ks_c, 7, 1) = 0 OR SUBSTRING(@ks_g, 7, 1) = 1) AND @ks_tp = 0 AND (@ks_vo = 1 OR @ks_vn = 3 OR @ks_vx > 0) AND @ks_vs + @ks_vt = 1 AND @ks_r3 = 3 AND @ks_ro + @ks_rn >= 3, 1, 0);
SELECT @ks_verok AS VersioneOk, IF(@ks_priv = 13, 1, 0) AS PrivilegiOk, IF(@ks_base = 66 AND @ks_eng = 4 AND @ks_dist = 3, 1, 0) AS TabelleDiPartenzaOk,
       @ks_c AS ColonneNuovePresenti, @ks_g AS ColonneNuoveGiuste, @ks_i AS IndiceNuovo, @ks_vn AS VisteNuove_su_3, @ks_vo AS VistaDiPartenza,
       @ks_rn AS RoutineNuoveGiuste_su_8, @ks_ro AS RoutineDiPartenza_su_3, @ks_si AS IndiciSeriali_su_2, @ks_vs AS VistaSerialiNuova, @ks_sp AS RoutineSerialiVecchie, @ks_tp AS TriggerVecchi,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_g = '1111111' AND @ks_i = 1 AND @ks_vn = 3 AND @ks_si = 2 AND @ks_vs = 1 AND @ks_rn = 8 AND @ks_sp = 0, 'PRODUZIONE_LAVORI_DB_VERIFY_OK', 'STOP: schema non completo') AS Esito;
SELECT (SELECT COUNT(*) FROM vproduzione) AS Lavori, (SELECT COUNT(*) FROM vproduzione_lavori_righe) AS RigheDeiLavori, (SELECT COUNT(*) FROM vproduzione_da_ordini WHERE DaProdurre > 0) AS RigheOrdineDaProdurre, (SELECT COUNT(*) FROM vproduzione_seriali) AS NumeriDiSerie;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261226_PRODUZIONE_LAVORI_DB_1B_rollback.sql

```sql
-- GESTIONALE-PRODUZIONE-SERIALI-1A (rollback): rimette routine, vista e colonne della produzione di base (GESTIONALE-PRODUZIONE-1A).
-- Serve la conferma, eseguita prima nella stessa sessione:  SET @KeepStoreConfirmProduzioneLavoriRollback = 1;
-- Si rifiuta (STOP, nessuna scrittura) se ci sono lavori aperti o quantita ancora impegnate: prima si chiudono o si annullano dal programma.
-- I lavori pronti restano come produzioni; si perdono consegna, legame con l ordine e data di fine. I numeri di serie restano nella tabella. Esito atteso: PRODUZIONE_LAVORI_DB_ROLLBACK_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- o manca la conferma, mette la sessione in SOLA LETTURA e poi si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, 'SELECT ''CONFERMA_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'produzione' AND COLUMN_NAME IN ('id', 'NProduzione', 'DataProduzione', 'pArticoliId', 'Qnt', 'TipoDistinta', 'CostoUnitario', 'Note', 'Utente', 'DataOperazione', 'Annullata', 'DataAnnullo', 'UtenteAnnullo', 'Richiesta')) OR (TABLE_NAME = 'produzione_righe' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'pArticoliId', 'ArticoliId', 'Qnt', 'QntUnitaria', 'Note')) OR (TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Ean', 'Descrizione1', 'PrezzoAcquisto', 'UmId')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoValorizzazione')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('articoliid', 'TipoDistinta')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'Note')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'articoli_tagliecolori' AND COLUMN_NAME IN ('ArticoliId')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'NDocumento', 'DataDocumento', 'StatiId', 'UtentiId', 'TipoDocumentiId')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('id', 'DocumentiId', 'ArticoliId', 'Qnt', 'QntEvasa', 'QntEvadibile', 'MagazziniId', 'TCid')) OR (TABLE_NAME = 'produzione_seriali' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Seriale')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Descrizione', 'ImpegnaQnt')) OR (TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('id', 'RagioneSociale', 'CognomeNome'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('produzione', 'produzione_righe', 'produzione_seriali', 'articoli_giacenze') AND ENGINE = 'InnoDB');
SET @ks_dist = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND COLUMN_NAME IN ('pArticoliId', 'ArticoliId', 'CostoRiga'));
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '2' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''));
SET @ks_i = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND INDEX_NAME = 'idx_DocumentiRigheId');
SET @ks_vn = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova,Ean,Stato,DataConsegna,DataPronto,UtentePronto,DocumentiRigheId,Versione,DocumentiId,NDocumento,DataDocumento,Cliente,OrdineAvviso', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_lavori_righe') = 'id,ProduzioneId,ArticoliId,Codice,Descrizione,UmId,Qnt,QntUnitaria,QntImpegnata,Note,CostoUnitario,Aperto,Disponibile,Manca', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_da_ordini') = 'DocumentiRigheId,DocumentiId,NDocumento,DataDocumento,TipoDocumento,StatiId,Cliente,ArticoliId,Codice,Descrizione,TipoDistinta,Qnt,QntEvasa,QntEvadibile,InLavorazione,DaProdurre,Giacenza', 1, 0);
SET @ks_vo = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova', 1, 0);
SET @ks_vx = (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vproduzione_lavori_righe', 'vproduzione_da_ordini'));
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli', 'ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneLavoroSalva|9c099345805648e4c313721eb1af346e9a1a885ce465f555e1d5508af62f07e9|7119af4ef6965f25700d3ca2c7cb8d25423b7f5a02f00f07bb286e2b7e513644', 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|3592d21c686e6149ccbf9b2bd24510f3c937780073f0eded1478a3410440ecec', 'ProduzioneLavoroAnnulla|9004da670c2dfdfdc8e67fc99a920642a21a0582fc81e4b102e60ad27c7b6052|a4fb25496f6cd74f995826cc6306ad0613341f6f3c5d59008df622a4c25ae1c5', 'ProduzioneSerialeAggiungi|71d26fa472c7f580c06b1949b54556129d81ae467d81e59fd266cc60a0247c67|871881cc2b3f337592b7272d725e1c0af0b28ea59370774ae87da07a0c7bd648', 'ProduzioneSerialeTogli|974fb8870c04c8efc6e19fab9b647d0f3dfeb3bbfade4d05d22f32cf55e4fdb9|49fd1a791299f55b915e15cc61ff1de65cb0a6adddc98a9cb3f1d56b7e93a576', 'ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|f159ab4b69e4dae88f46dcd54ab1aabdff9974452dd2f0cb3284266066c370ca', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|94142ef88c5f34b3d6aa413ea2564d3a827232f19c40db6b55639ef5d7972ee6')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|680c14ffcebc0a23e28306a2b1462e09aa13440c5758a06d8886521f01213030');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|eefc03589bcdee1319915ff1ca2b07ea794b5c219093b8ecf768502b0847c089', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|a81ad5e5f9b2775bb438cdcc29882271ff5caa358e4f5923b3e388e8b10cfe24')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|94296d79abb77352efaf8ddbd6b7f16330ebadc228c4d84eca82c3cdaaa09bb7');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla', 'ArticoloInDocumenti'));
SET @ks_si = IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_ProduzioneId') = 'produzioneid/1/-', 1, 0) + IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_Seriale') = 'seriale/1/-', 1, 0);
SET @ks_vs = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale,Descrizione,Prodotto,NProduzione,DataProduzione,DataPronto,Stato,ProdottoId,ProdottoCodice,ProdottoDescrizione,DocumentiId,NDocumento,DataDocumento,Cliente', 1, 0);
SET @ks_vt = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale', 1, 0);
SET @ks_sp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newproduzione_seriali', 'Modproduzione_seriali', 'Delproduzione_seriali'));
SET @ks_tp = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.EVENT_OBJECT_TABLE IN ('produzione', 'produzione_righe', 'produzione_seriali'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 66 AND @ks_eng = 4 AND @ks_dist = 3 AND (SUBSTRING(@ks_c, 1, 1) = 0 OR SUBSTRING(@ks_g, 1, 1) = 1) AND (SUBSTRING(@ks_c, 2, 1) = 0 OR SUBSTRING(@ks_g, 2, 1) = 1) AND (SUBSTRING(@ks_c, 3, 1) = 0 OR SUBSTRING(@ks_g, 3, 1) = 1) AND (SUBSTRING(@ks_c, 4, 1) = 0 OR SUBSTRING(@ks_g, 4, 1) = 1) AND (SUBSTRING(@ks_c, 5, 1) = 0 OR SUBSTRING(@ks_g, 5, 1) = 1) AND (SUBSTRING(@ks_c, 6, 1) = 0 OR SUBSTRING(@ks_g, 6, 1) = 1) AND (SUBSTRING(@ks_c, 7, 1) = 0 OR SUBSTRING(@ks_g, 7, 1) = 1) AND @ks_tp = 0 AND (@ks_vo = 1 OR @ks_vn = 3 OR @ks_vx > 0) AND @ks_vs + @ks_vt = 1 AND @ks_r3 = 3 AND @ks_ro + @ks_rn >= 3, 1, 0);
SET @ks_d1 = 0;
SET @ks_d2 = 0;
SET @ks_s = IF(SUBSTRING(@ks_c, 1, 1) = 1, 'SELECT COUNT(*) INTO @ks_d1 FROM produzione WHERE Stato <> 2 AND COALESCE(Annullata, 0) = 0', 'SELECT 0 INTO @ks_d1');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(SUBSTRING(@ks_c, 7, 1) = 1, 'SELECT COUNT(*) INTO @ks_d2 FROM produzione_righe WHERE QntImpegnata <> 0', 'SELECT 0 INTO @ks_d2');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT @ks_d1 AS LavoriAperti, @ks_d2 AS RigheImpegnate;
SET @ks_pre = IF(@ks_pre = 1 AND @ks_d1 = 0 AND @ks_d2 = 0, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1 AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;
SET @ks_sql_mode_prima = @@session.sql_mode;
SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';

-- via il nuovo
DROP PROCEDURE IF EXISTS ProduzioneLavoroSalva;
DROP PROCEDURE IF EXISTS ProduzioneLavoroPronto;
DROP PROCEDURE IF EXISTS ProduzioneLavoroAnnulla;
DROP PROCEDURE IF EXISTS ProduzioneSerialeAggiungi;
DROP PROCEDURE IF EXISTS ProduzioneSerialeTogli;

-- routine com erano
DROP PROCEDURE IF EXISTS ArticoloInDocumenti;
DELIMITER $$
CREATE PROCEDURE ArticoloInDocumenti(IN parArticoliId int)
BEGIN
  if pararticoliId=0 then
    begin
      SELECT DISTINCT
        tipodocumenti.Descrizione AS TipoDoc
        ,case when u.clienti=1 then documenti.NDocumento else documenti.NProtocollo end as NDocumento
        ,CASE WHEN u.clienti=1 THEN documenti.DataDocumento ELSE documenti.DataProtocollo END AS DataDocumento
        ,CONCAT(utenti.RagioneSociale,' ',IFNULL(utenti.CognomeNome,'')) AS Utente
        ,documentipie.TotaleDocumento
      FROM
        documenti
        INNER JOIN documentirighe ON documentirighe.DocumentiId=documenti.id
        INNER JOIN documentipie ON documentipie.documentiid=documenti.id
        INNER JOIN tipodocumenti ON tipodocumenti.id=documenti.TipoDocumentiId
        INNER JOIN utenti ON utenti.id=documenti.utentiid
        inner join utentitipo U on utenti.UtentiTipoId=U.id
      ORDER BY documenti.datadocumento DESC,documenti.ndocumento,documenti.TipoDocumentiId;
    end;
  else
    BEGIN
      SELECT x.TipoDoc, x.Segno, x.Qnt, x.Evasa, x.Evadibile, x.NDocumento, x.DataDocumento, x.Utente, x.prezzo, x.sc1, x.sc2, x.sc3, x.iva
        FROM (
          SELECT tipodocumenti.Descrizione AS TipoDoc,
                 CASE WHEN tipodocumenti.Segno < 0 THEN 'Scarico' WHEN tipodocumenti.Segno > 0 THEN 'Carico' ELSE 'No Mov.' END AS Segno,
                 CASE WHEN tipodocumenti.Segno <> 0 THEN documentirighe.Qnt * tipodocumenti.Segno ELSE documentirighe.Qnt END AS Qnt,
                 documentirighe.QntEvasa AS Evasa, documentirighe.QntEvadibile AS Evadibile,
                 CASE WHEN u.clienti = 1 THEN documenti.NDocumento ELSE documenti.NProtocollo END AS NDocumento,
                 CASE WHEN u.clienti = 1 THEN documenti.DataDocumento ELSE documenti.DataProtocollo END AS DataDocumento,
                 CONCAT(utenti.RagioneSociale, ' ', IFNULL(utenti.CognomeNome, '')) AS Utente,
                 documentirighe.prezzo AS prezzo, documentirighe.sc1 AS sc1, documentirighe.sc2 AS sc2, documentirighe.sc3 AS sc3, documentirighe.iva AS iva,
                 documenti.DataDocumento AS OrdineData, documenti.NDocumento AS OrdineNumero, documenti.TipoDocumentiId AS OrdineTipo
            FROM documenti
                 INNER JOIN documentirighe ON documentirighe.DocumentiId = documenti.id
                 INNER JOIN documentipie ON documentipie.DocumentiId = documenti.id
                 INNER JOIN tipodocumenti ON tipodocumenti.id = documenti.TipoDocumentiId
                 INNER JOIN utenti ON utenti.id = documenti.UtentiId
                 INNER JOIN utentitipo u ON utenti.UtentiTipoId = u.id
           WHERE documentirighe.ArticoliId = parArticoliId
          UNION ALL
          SELECT CONVERT('Produzione' USING utf8mb4) COLLATE utf8mb4_0900_ai_ci, 'Carico', p.Qnt, 0, 0, CONVERT(p.NProduzione USING utf8mb4) COLLATE utf8mb4_0900_ai_ci, p.DataProduzione, CONVERT('Prodotto in casa' USING utf8mb4) COLLATE utf8mb4_0900_ai_ci,
                 NULL, NULL, NULL, NULL, NULL, p.DataProduzione, p.NProduzione, 0
            FROM produzione p WHERE p.pArticoliId = parArticoliId AND p.Richiesta IS NOT NULL AND p.Annullata = 0
          UNION ALL
          SELECT CONVERT('Produzione' USING utf8mb4) COLLATE utf8mb4_0900_ai_ci, 'Scarico', -r.Qnt, 0, 0, CONVERT(p.NProduzione USING utf8mb4) COLLATE utf8mb4_0900_ai_ci, p.DataProduzione, CONVERT(CONCAT('Usato per ', COALESCE(a.Codice, '')) USING utf8mb4) COLLATE utf8mb4_0900_ai_ci,
                 NULL, NULL, NULL, NULL, NULL, p.DataProduzione, p.NProduzione, 0
            FROM produzione_righe r INNER JOIN produzione p ON p.id = r.ProduzioneId LEFT JOIN articoli a ON a.id = p.pArticoliId
           WHERE r.ArticoliId = parArticoliId AND p.Richiesta IS NOT NULL AND p.Annullata = 0
        ) x
       ORDER BY x.OrdineData DESC, x.OrdineNumero, x.OrdineTipo;
    END;
  end if;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS ProduzioneSalva;
DELIMITER $$
CREATE PROCEDURE ProduzioneSalva(IN parArticoliId int, IN parQnt decimal(15,3), IN parImpronta varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parRichiesta char(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parUtente varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNote varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProsegui tinyint, OUT parRetVal int)
BEGIN
  DECLARE vBlocco VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64);
  DECLARE vPreso INT DEFAULT 0;
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vFine INT DEFAULT 0;
  DECLARE vArticolo INT DEFAULT 0;
  DECLARE vServe DECIMAL(24,5) DEFAULT 0;
  DECLARE vC INT DEFAULT 0;
  DECLARE vG DECIMAL(24,5) DEFAULT 0;
  DECLARE vI DECIMAL(24,5) DEFAULT 0;
  DECLARE vN INT DEFAULT 0;
  DECLARE vId INT DEFAULT NULL;
  DECLARE vVecchioArticolo INT DEFAULT NULL;
  DECLARE vVecchiaQnt DECIMAL(15,3) DEFAULT NULL;
  DECLARE vQnt DECIMAL(15,3) DEFAULT 0;
  DECLARE vTipo CHAR(1) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vImpronta VARCHAR(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vMassimo DECIMAL(40,6) DEFAULT 0;
  DECLARE vMancano INT DEFAULT 0;
  DECLARE vPrimaProdotto DECIMAL(24,5) DEFAULT 0;
  DECLARE vPrimaComponenti DECIMAL(30,5) DEFAULT 0;
  DECLARE vDopo DECIMAL(30,5) DEFAULT 0;
  DECLARE vNumero INT DEFAULT 0;
  DECLARE vCosto DECIMAL(15,5) DEFAULT 0;
  DECLARE vRighe CURSOR FOR
    SELECT t.ArticoliId, t.Serve FROM (
      SELECT d.ArticoliId AS ArticoliId, CAST(SUM(CAST(d.Qnt AS DECIMAL(15,3))) * parQnt AS DECIMAL(24,5)) AS Serve
        FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId AND d.ArticoliId > 0 AND d.Qnt > 0 GROUP BY d.ArticoliId
      UNION ALL SELECT parArticoliId, 0) t ORDER BY t.ArticoliId;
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
  IF parRichiesta IS NULL OR CHAR_LENGTH(parRichiesta) <> 36 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RICHIESTA_NON_VALIDA';
  END IF;
  IF parQnt IS NULL OR parQnt <= 0 OR parQnt > 99999 OR parQnt <> ROUND(parQnt, 2) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_QUANTITA_NON_VALIDA';
  END IF;
  IF parArticoliId IS NULL OR NOT EXISTS (SELECT 1 FROM articoli a WHERE a.id = parArticoliId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_ARTICOLO_INESISTENTE';
  END IF;
  SET vQnt = parQnt;
  IF COALESCE(GET_LOCK(vBlocco, 10), 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_OCCUPATA_RIPROVARE';
  END IF;
  SET vPreso = 1;
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET vTrn = 1;
  SELECT MAX(p.id), MAX(p.pArticoliId), MAX(p.Qnt) INTO vId, vVecchioArticolo, vVecchiaQnt FROM produzione p WHERE p.Richiesta = parRichiesta;
  IF vId IS NOT NULL THEN
    IF vVecchioArticolo <> parArticoliId OR vVecchiaQnt <> parQnt THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RICHIESTA_GIA_USATA';
    END IF;
  ELSE
    IF EXISTS (SELECT 1 FROM aziende z WHERE COALESCE(z.TC, 0) <> 0) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_TAGLIE_E_COLORI_NON_GESTITI';
    END IF;
    SELECT MAX(p.TipoDistinta) INTO vTipo FROM articoli_padcom p WHERE p.articoliid = parArticoliId;
    IF vTipo IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_SENZA_DISTINTA';
    END IF;
    IF vTipo NOT IN ('K', 'A') THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_DISTINTA_SOLO_COSTO';
    END IF;
    SELECT CONCAT_WS('|', COUNT(*), COALESCE(MAX(d.id), 0), COALESCE(SUM(d.id), 0), vTipo) INTO vImpronta FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId;
    IF COALESCE(CAST(parImpronta AS BINARY) <> CAST(vImpronta AS BINARY), 1) = 1 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_DISTINTA_CAMBIATA';
    END IF;
    SELECT COUNT(DISTINCT d.ArticoliId), COALESCE(MAX(CAST(d.Qnt AS DECIMAL(15,3))), 0) * parQnt INTO vN, vMassimo
      FROM articoli_distinta d JOIN articoli a ON a.id = d.ArticoliId WHERE d.pArticoliId = parArticoliId AND d.ArticoliId > 0 AND d.Qnt > 0;
    IF vN = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_SENZA_COMPONENTI';
    END IF;
    IF vN <> (SELECT COUNT(*) FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId AND d.ArticoliId > 0) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_COMPONENTE_NON_VALIDO';
    END IF;
    IF vMassimo > 999999999 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_QUANTITA_NON_VALIDA';
    END IF;
    SET vFine = 0;
    OPEN vRighe;
    leggi: LOOP
      FETCH vRighe INTO vArticolo, vServe;
      IF vFine = 1 THEN
        LEAVE leggi;
      END IF;
      SELECT COUNT(*), COALESCE(MAX(CAST(g.Giacenza AS DECIMAL(24,5))), 0), COALESCE(MAX(CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(24,5))), 0) INTO vC, vG, vI
        FROM articoli_giacenze g WHERE g.MagazziniId = 1 AND g.ArticoliId = vArticolo AND g.TCid = -1 FOR UPDATE;
      IF vC = 0 THEN
        INSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, TCid) VALUES (1, vArticolo, 0, -1);
      END IF;
      IF vArticolo = parArticoliId THEN
        SET vPrimaProdotto = vG;
      ELSE
        SET vPrimaComponenti = vPrimaComponenti + vG;
        IF vG - vI < vServe THEN
          SET vMancano = vMancano + 1;
        END IF;
      END IF;
    END LOOP;
    CLOSE vRighe;
    IF vMancano > 0 AND COALESCE(parProsegui, 0) <> 1 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_COMPONENTI_MANCANTI';
    END IF;
    SELECT COALESCE(MAX(p.NProduzione), 0) + 1 INTO vNumero FROM produzione p WHERE p.DataProduzione >= MAKEDATE(YEAR(CURDATE()), 1) AND p.DataProduzione < MAKEDATE(YEAR(CURDATE()) + 1, 1);
    SELECT CAST(LEAST(ROUND(COALESCE(SUM(v.CostoRiga), 0), 5), 9999999999.99999) AS DECIMAL(15,5)) INTO vCosto FROM vdistintabaserighe v WHERE v.pArticoliId = parArticoliId;
    INSERT INTO produzione (NProduzione, DataProduzione, pArticoliId, Qnt, TipoDistinta, CostoUnitario, Note, Utente, DataOperazione, Annullata, Richiesta)
    VALUES (vNumero, CURDATE(), parArticoliId, parQnt, vTipo, vCosto, NULLIF(TRIM(COALESCE(parNote, '')), ''), parUtente, NOW(), 0, parRichiesta);
    SET vId = LAST_INSERT_ID();
    SELECT COALESCE(SUM(CAST(g.Giacenza AS DECIMAL(24,5))), 0) INTO vDopo FROM articoli_giacenze g WHERE g.MagazziniId = 1 AND g.TCid = -1 AND g.ArticoliId = parArticoliId;
    IF vDopo <> vPrimaProdotto THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_DATABASE_NON_ALLINEATO';
    END IF;
    INSERT INTO produzione_righe (ProduzioneId, pArticoliId, ArticoliId, Qnt, QntUnitaria, Note)
    SELECT vId, parArticoliId, d.ArticoliId, CAST(SUM(CAST(d.Qnt AS DECIMAL(15,3))) * parQnt AS DECIMAL(15,5)), SUM(CAST(d.Qnt AS DECIMAL(15,3))), MAX(d.Note)
      FROM articoli_distinta d WHERE d.pArticoliId = parArticoliId AND d.ArticoliId > 0 AND d.Qnt > 0 GROUP BY d.ArticoliId ORDER BY MIN(d.id);
    SELECT COALESCE(SUM(CAST(g.Giacenza AS DECIMAL(24,5))), 0) INTO vDopo FROM articoli_giacenze g
     WHERE g.MagazziniId = 1 AND g.TCid = -1 AND g.ArticoliId IN (SELECT r.ArticoliId FROM produzione_righe r WHERE r.ProduzioneId = vId);
    IF vDopo <> vPrimaComponenti THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_DATABASE_NON_ALLINEATO';
    END IF;
    UPDATE articoli_giacenze g JOIN produzione_righe r ON r.ArticoliId = g.ArticoliId
       SET g.Giacenza = CAST(CAST(g.Giacenza AS DECIMAL(24,5)) - r.Qnt AS DECIMAL(24,5))
     WHERE r.ProduzioneId = vId AND g.MagazziniId = 1 AND g.TCid = -1;
    UPDATE articoli_giacenze g SET g.Giacenza = CAST(CAST(g.Giacenza AS DECIMAL(24,5)) + vQnt AS DECIMAL(24,5))
     WHERE g.ArticoliId = parArticoliId AND g.MagazziniId = 1 AND g.TCid = -1;
  END IF;
  COMMIT;
  SET vTrn = 0;
  DO RELEASE_LOCK(vBlocco);
  SET vPreso = 0;
  SET parRetVal = vId;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS ProduzioneAnnulla;
DELIMITER $$
CREATE PROCEDURE ProduzioneAnnulla(IN parId int, IN parUtente varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProsegui tinyint, OUT parRetVal int)
BEGIN
  DECLARE vBlocco VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64);
  DECLARE vPreso INT DEFAULT 0;
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vFine INT DEFAULT 0;
  DECLARE vArticolo INT DEFAULT 0;
  DECLARE vC INT DEFAULT 0;
  DECLARE vG DECIMAL(24,5) DEFAULT 0;
  DECLARE vI DECIMAL(24,5) DEFAULT 0;
  DECLARE vProdotto INT DEFAULT NULL;
  DECLARE vQnt DECIMAL(15,3) DEFAULT 0;
  DECLARE vAnnullata INT DEFAULT 0;
  DECLARE vNuova INT DEFAULT 0;
  DECLARE vUscito INT DEFAULT 0;
  DECLARE vRighe CURSOR FOR
    SELECT t.ArticoliId FROM (SELECT r.ArticoliId AS ArticoliId FROM produzione_righe r WHERE r.ProduzioneId = parId UNION SELECT vProdotto) t ORDER BY t.ArticoliId;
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
  SELECT MAX(p.pArticoliId), COALESCE(MAX(p.Qnt), 0), COALESCE(MAX(p.Annullata), 0), COUNT(p.Richiesta) INTO vProdotto, vQnt, vAnnullata, vNuova FROM produzione p WHERE p.id = parId FOR UPDATE;
  IF vProdotto IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_INESISTENTE';
  END IF;
  IF vNuova = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_VECCHIA_NON_ANNULLABILE';
  END IF;
  IF vAnnullata <> 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_GIA_ANNULLATA';
  END IF;
  SET vFine = 0;
  OPEN vRighe;
  leggi: LOOP
    FETCH vRighe INTO vArticolo;
    IF vFine = 1 THEN
      LEAVE leggi;
    END IF;
    SELECT COUNT(*), COALESCE(MAX(CAST(g.Giacenza AS DECIMAL(24,5))), 0), COALESCE(MAX(CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(24,5))), 0) INTO vC, vG, vI
      FROM articoli_giacenze g WHERE g.MagazziniId = 1 AND g.ArticoliId = vArticolo AND g.TCid = -1 FOR UPDATE;
    IF vC = 0 THEN
      INSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, TCid) VALUES (1, vArticolo, 0, -1);
    END IF;
    IF vArticolo = vProdotto AND vG - vI < vQnt THEN
      SET vUscito = 1;
    END IF;
  END LOOP;
  CLOSE vRighe;
  IF vUscito = 1 AND COALESCE(parProsegui, 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_PRODOTTO_GIA_USCITO';
  END IF;
  UPDATE articoli_giacenze g JOIN produzione_righe r ON r.ArticoliId = g.ArticoliId
     SET g.Giacenza = CAST(CAST(g.Giacenza AS DECIMAL(24,5)) + r.Qnt AS DECIMAL(24,5))
   WHERE r.ProduzioneId = parId AND g.MagazziniId = 1 AND g.TCid = -1;
  UPDATE articoli_giacenze g SET g.Giacenza = CAST(CAST(g.Giacenza AS DECIMAL(24,5)) - vQnt AS DECIMAL(24,5))
   WHERE g.ArticoliId = vProdotto AND g.MagazziniId = 1 AND g.TCid = -1;
  UPDATE produzione SET Annullata = 1, DataAnnullo = NOW(), UtenteAnnullo = parUtente WHERE id = parId;
  COMMIT;
  SET vTrn = 0;
  DO RELEASE_LOCK(vBlocco);
  SET vPreso = 0;
  SET parRetVal = parId;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS Newproduzione_seriali;
DELIMITER $$
CREATE PROCEDURE Newproduzione_seriali(IN parProduzioneId int, IN parArticoliId int, IN parSeriale varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci, OUT parRetVal int)
BEGIN
  Insert into produzione_seriali set ProduzioneId=parProduzioneId, ArticoliId=parArticoliId, Seriale=parSeriale;
Select max(id) into parRetVal from produzione_seriali;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS Modproduzione_seriali;
DELIMITER $$
CREATE PROCEDURE Modproduzione_seriali(IN parProduzioneId int, IN parArticoliId int, IN parSeriale varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci, IN parId int, OUT parRetVal int)
BEGIN
  Update produzione_seriali set ProduzioneId=parProduzioneId, ArticoliId=parArticoliId, Seriale=parSeriale Where Id=parID;
set parRetVal=parID;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS Delproduzione_seriali;
DELIMITER $$
CREATE PROCEDURE Delproduzione_seriali(IN parId int)
BEGIN
  Delete From produzione_seriali Where Id=parID;
END$$
DELIMITER ;

-- viste, indici e colonne com erano
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, IF(1 = 1, 'CREATE OR REPLACE VIEW vproduzione AS SELECT p.id AS id, p.NProduzione AS NProduzione, p.DataProduzione AS DataProduzione, p.pArticoliId AS pArticoliId, a.Descrizione1 AS Descrizione1, p.Qnt AS Qnt, a.Codice AS Codice, p.TipoDistinta AS TipoDistinta, p.CostoUnitario AS CostoUnitario, p.Note AS Note, p.Utente AS Utente, p.DataOperazione AS DataOperazione, p.Annullata AS Annullata, p.DataAnnullo AS DataAnnullo, p.UtenteAnnullo AS UtenteAnnullo, IF(p.Richiesta IS NULL, 0, 1) AS Nuova FROM produzione p JOIN articoli a ON p.pArticoliId = a.id', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, IF(1 = 1, 'DROP VIEW IF EXISTS vproduzione_lavori_righe', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, IF(1 = 1, 'DROP VIEW IF EXISTS vproduzione_da_ordini', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, IF(1 = 1, 'CREATE OR REPLACE VIEW vproduzione_seriali AS SELECT produzione_seriali.id AS id, produzione_seriali.ProduzioneId AS ProduzioneId, produzione_seriali.ArticoliId AS ArticoliId, articoli.Codice AS Codice, produzione_seriali.Seriale AS Seriale FROM produzione_seriali JOIN articoli ON produzione_seriali.ArticoliId = articoli.id', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, IF((SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_ProduzioneId') = 1, 'ALTER TABLE produzione_seriali DROP INDEX idx_seriali_ProduzioneId', 'SELECT ''idx_seriali_ProduzioneId: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, IF((SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_Seriale') = 1, 'ALTER TABLE produzione_seriali DROP INDEX idx_seriali_Seriale', 'SELECT ''idx_seriali_Seriale: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_i = 1, 'ALTER TABLE produzione DROP INDEX idx_DocumentiRigheId', 'SELECT ''idx_DocumentiRigheId: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 7, 1) = 1, 'ALTER TABLE produzione_righe DROP COLUMN QntImpegnata', 'SELECT ''produzione_righe.QntImpegnata: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 6, 1) = 1, 'ALTER TABLE produzione DROP COLUMN Versione', 'SELECT ''produzione.Versione: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 5, 1) = 1, 'ALTER TABLE produzione DROP COLUMN DocumentiRigheId', 'SELECT ''produzione.DocumentiRigheId: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 4, 1) = 1, 'ALTER TABLE produzione DROP COLUMN UtentePronto', 'SELECT ''produzione.UtentePronto: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 3, 1) = 1, 'ALTER TABLE produzione DROP COLUMN DataPronto', 'SELECT ''produzione.DataPronto: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 2, 1) = 1, 'ALTER TABLE produzione DROP COLUMN DataConsegna', 'SELECT ''produzione.DataConsegna: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1, IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 1, 1) = 1, 'ALTER TABLE produzione DROP COLUMN Stato', 'SELECT ''produzione.Stato: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET SESSION sql_mode = @ks_sql_mode_prima;
-- controllo finale
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'INDEX', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'produzione' AND COLUMN_NAME IN ('id', 'NProduzione', 'DataProduzione', 'pArticoliId', 'Qnt', 'TipoDistinta', 'CostoUnitario', 'Note', 'Utente', 'DataOperazione', 'Annullata', 'DataAnnullo', 'UtenteAnnullo', 'Richiesta')) OR (TABLE_NAME = 'produzione_righe' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'pArticoliId', 'ArticoliId', 'Qnt', 'QntUnitaria', 'Note')) OR (TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Ean', 'Descrizione1', 'PrezzoAcquisto', 'UmId')) OR (TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoValorizzazione')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('articoliid', 'TipoDistinta')) OR (TABLE_NAME = 'articoli_distinta' AND COLUMN_NAME IN ('id', 'pArticoliId', 'ArticoliId', 'Qnt', 'Note')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'Giacenza', 'Impegnata', 'TCid')) OR (TABLE_NAME = 'articoli_tagliecolori' AND COLUMN_NAME IN ('ArticoliId')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'NDocumento', 'DataDocumento', 'StatiId', 'UtentiId', 'TipoDocumentiId')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('id', 'DocumentiId', 'ArticoliId', 'Qnt', 'QntEvasa', 'QntEvadibile', 'MagazziniId', 'TCid')) OR (TABLE_NAME = 'produzione_seriali' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Seriale')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Descrizione', 'ImpegnaQnt')) OR (TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('id', 'RagioneSociale', 'CognomeNome'))));
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('produzione', 'produzione_righe', 'produzione_seriali', 'articoli_giacenze') AND ENGINE = 'InnoDB');
SET @ks_dist = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vdistintabaserighe' AND COLUMN_NAME IN ('pArticoliId', 'ArticoliId', 'CostoRiga'));
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Stato' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '2' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataConsegna' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DataPronto' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'UtentePronto' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'DocumentiRigheId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND COLUMN_NAME = 'Versione' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntImpegnata' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0.00000' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = ''));
SET @ks_i = (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione' AND INDEX_NAME = 'idx_DocumentiRigheId');
SET @ks_vn = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova,Ean,Stato,DataConsegna,DataPronto,UtentePronto,DocumentiRigheId,Versione,DocumentiId,NDocumento,DataDocumento,Cliente,OrdineAvviso', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_lavori_righe') = 'id,ProduzioneId,ArticoliId,Codice,Descrizione,UmId,Qnt,QntUnitaria,QntImpegnata,Note,CostoUnitario,Aperto,Disponibile,Manca', 1, 0) + IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_da_ordini') = 'DocumentiRigheId,DocumentiId,NDocumento,DataDocumento,TipoDocumento,StatiId,Cliente,ArticoliId,Codice,Descrizione,TipoDistinta,Qnt,QntEvasa,QntEvadibile,InLavorazione,DaProdurre,Giacenza', 1, 0);
SET @ks_vo = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione') = 'id,NProduzione,DataProduzione,pArticoliId,Descrizione1,Qnt,Codice,TipoDistinta,CostoUnitario,Note,Utente,DataOperazione,Annullata,DataAnnullo,UtenteAnnullo,Nuova', 1, 0);
SET @ks_vx = (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vproduzione_lavori_righe', 'vproduzione_da_ordini'));
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroPronto', 'ProduzioneLavoroAnnulla', 'ProduzioneSerialeAggiungi', 'ProduzioneSerialeTogli', 'ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneLavoroSalva|9c099345805648e4c313721eb1af346e9a1a885ce465f555e1d5508af62f07e9|7119af4ef6965f25700d3ca2c7cb8d25423b7f5a02f00f07bb286e2b7e513644', 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|3592d21c686e6149ccbf9b2bd24510f3c937780073f0eded1478a3410440ecec', 'ProduzioneLavoroAnnulla|9004da670c2dfdfdc8e67fc99a920642a21a0582fc81e4b102e60ad27c7b6052|a4fb25496f6cd74f995826cc6306ad0613341f6f3c5d59008df622a4c25ae1c5', 'ProduzioneSerialeAggiungi|71d26fa472c7f580c06b1949b54556129d81ae467d81e59fd266cc60a0247c67|871881cc2b3f337592b7272d725e1c0af0b28ea59370774ae87da07a0c7bd648', 'ProduzioneSerialeTogli|974fb8870c04c8efc6e19fab9b647d0f3dfeb3bbfade4d05d22f32cf55e4fdb9|49fd1a791299f55b915e15cc61ff1de65cb0a6adddc98a9cb3f1d56b7e93a576', 'ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|f159ab4b69e4dae88f46dcd54ab1aabdff9974452dd2f0cb3284266066c370ca', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|94142ef88c5f34b3d6aa413ea2564d3a827232f19c40db6b55639ef5d7972ee6')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|680c14ffcebc0a23e28306a2b1462e09aa13440c5758a06d8886521f01213030');
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ProduzioneSalva|ce835414b3f1e45fc3c37b99f7967e1cd3a0aad72b4e480c0c685662840a7d00|eefc03589bcdee1319915ff1ca2b07ea794b5c219093b8ecf768502b0847c089', 'ProduzioneAnnulla|3af138140bf7aadbdec38a3251907766e8411991dad8a921ae057e6758848a0b|a81ad5e5f9b2775bb438cdcc29882271ff5caa358e4f5923b3e388e8b10cfe24')) + (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ArticoloInDocumenti') AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ArticoloInDocumenti|c3cc1e23f6d77932ee319319567e2a7da4a0c5573b5bd21cc4ef1626e7874c19|94296d79abb77352efaf8ddbd6b7f16330ebadc228c4d84eca82c3cdaaa09bb7');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla', 'ArticoloInDocumenti'));
SET @ks_si = IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_ProduzioneId') = 'produzioneid/1/-', 1, 0) + IF((SELECT GROUP_CONCAT(CONCAT_WS('/', LOWER(COLUMN_NAME), NON_UNIQUE, COALESCE(SUB_PART, '-')) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_seriali' AND INDEX_NAME = 'idx_seriali_Seriale') = 'seriale/1/-', 1, 0);
SET @ks_vs = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale,Descrizione,Prodotto,NProduzione,DataProduzione,DataPronto,Stato,ProdottoId,ProdottoCodice,ProdottoDescrizione,DocumentiId,NDocumento,DataDocumento,Cliente', 1, 0);
SET @ks_vt = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vproduzione_seriali') = 'id,ProduzioneId,ArticoliId,Codice,Seriale', 1, 0);
SET @ks_sp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('Newproduzione_seriali', 'Modproduzione_seriali', 'Delproduzione_seriali'));
SET @ks_tp = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.EVENT_OBJECT_TABLE IN ('produzione', 'produzione_righe', 'produzione_seriali'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 13 AND @ks_base = 66 AND @ks_eng = 4 AND @ks_dist = 3 AND (SUBSTRING(@ks_c, 1, 1) = 0 OR SUBSTRING(@ks_g, 1, 1) = 1) AND (SUBSTRING(@ks_c, 2, 1) = 0 OR SUBSTRING(@ks_g, 2, 1) = 1) AND (SUBSTRING(@ks_c, 3, 1) = 0 OR SUBSTRING(@ks_g, 3, 1) = 1) AND (SUBSTRING(@ks_c, 4, 1) = 0 OR SUBSTRING(@ks_g, 4, 1) = 1) AND (SUBSTRING(@ks_c, 5, 1) = 0 OR SUBSTRING(@ks_g, 5, 1) = 1) AND (SUBSTRING(@ks_c, 6, 1) = 0 OR SUBSTRING(@ks_g, 6, 1) = 1) AND (SUBSTRING(@ks_c, 7, 1) = 0 OR SUBSTRING(@ks_g, 7, 1) = 1) AND @ks_tp = 0 AND (@ks_vo = 1 OR @ks_vn = 3 OR @ks_vx > 0) AND @ks_vs + @ks_vt = 1 AND @ks_r3 = 3 AND @ks_ro + @ks_rn >= 3, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmProduzioneLavoriRollback, 0) = 1 AND @ks_pre = 1 AND @ks_c = '0000000' AND @ks_i = 0 AND @ks_vo = 1 AND @ks_vx = 0 AND @ks_rp = 0 AND @ks_ro = 3 AND @ks_si = 0 AND @ks_vt = 1 AND @ks_sp = 3, 'PRODUZIONE_LAVORI_DB_ROLLBACK_OK', 'STOP: ritorno non completo, rieseguire questo blocco') AS Esito, @ks_c AS ColonneRimaste, @ks_ro AS RoutineDiPartenza_su_3;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
SET @ks_d1 = NULL;
SET @ks_d2 = NULL;
SET @KeepStoreConfirmProduzioneLavoriRollback = NULL;
```
