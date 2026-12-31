# Script `CONTO-VENDITE-DATI-1A`: conto vendite degli articoli

La Scheda articolo del gestionale, fino alla correzione del 31/12/2026, salvando un articolo scriveva il conto degli acquisti anche come conto delle vendite. Questi script rimettono il conto vendite predefinito negli articoli abilitati rimasti sbagliati. Non toccano documenti, fatture ne prima nota: quelle le decide il commercialista.

**Quando:** solo dopo che il gestionale corretto (`master` da `ca21f73` in poi) è installato su **tutte** le postazioni, coi gestionali chiusi. Prima non serve: la versione vecchia li rovinerebbe di nuovo.

**Chi:** GERMANO, su `taikun`, collegato in SQLyog come `ks_taikun`. Con un altro database o un altro utente lo script dà errore e non scrive niente. Il programma di allineamento copia la struttura, non questi dati: negli altri database si eseguono gli stessi blocchi, cambiando solo le righe `@ks_database_atteso` e `@ks_account_atteso`.

**Passi**
1. In SQLyog scegliere il database `taikun` e controllare che il titolo della finestra dica `ks_taikun@...`.
2. Copiare il blocco **preflight** ed eseguirlo tutto. Deve uscire `CONTO_VENDITE_PREFLIGHT_OK`. Annotare il numero sotto `ArticoliDaCorreggere` (nella copia del 23/12/2026 era 782; oggi può essere diverso). Se è 0, ci si ferma: non c'è niente da fare.
3. Copiare il blocco **forward** e scrivere quel numero al posto dello 0 in `SET @ks_articoli_attesi = 0;`. Eseguirlo tutto, una volta. Deve uscire `CONTO_VENDITE_FORWARD_OK`.
4. Copiare in un file di testo i valori interi di `ElencoId` e `ImprontaElenco` e conservarli: servono solo per tornare indietro.
5. Eseguire il blocco **verify**: deve uscire `CONTO_VENDITE_VERIFY_OK`. Rifarlo dopo una settimana: se il numero non è più 0, qualche postazione usa ancora il programma vecchio.

Se esce un errore che comincia con `KEEPSTORE_STOP`, o una riga con `STOP`, non si prosegue. Il **rollback** non fa parte dei passi.

**Che cosa resta com'è**
- Fatture e prima nota già scritte: decide il commercialista.
- DDT, ordini e preventivi ancora aperti: nessuno script. Quando si importano in un documento nuovo, il gestionale rilegge il conto dall'articolo.
- Articoli disabilitati: il preflight li conta. Vanno controllati quando si riattivano.
- Articoli con lo stesso conto per acquisti e vendite, ma diverso da quello predefinito: può essere voluto.

## 20261231_CONTO_VENDITE_DATI_1A_preflight.sql

```sql
-- CONTO-VENDITE-DATI-1A (preflight, SOLA LETTURA). Non cambia niente. Esito atteso: CONTO_VENDITE_PREFLIGHT_OK.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk, IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- I due conti si leggono dai conti predefiniti (contidefault): lo script vale solo se sono uno per tipo e diversi fra loro.
SET @ks_acq = (SELECT MIN(ArtAcquisto) FROM contidefault);
SET @ks_ven = (SELECT MIN(ArtVendita) FROM contidefault);
SET @ks_conti_ok = IF((SELECT COUNT(DISTINCT ArtAcquisto) = 1 AND COUNT(DISTINCT ArtVendita) = 1 FROM contidefault) AND @ks_acq > 0 AND @ks_ven > 0 AND @ks_acq <> @ks_ven AND (SELECT COUNT(*) FROM conti2 WHERE id IN (@ks_acq, @ks_ven)) = 2, 1, 0);
SELECT @ks_acq AS ContoAcquisti, (SELECT Descrizione FROM conti2 WHERE id = @ks_acq) AS NomeContoAcquisti, @ks_ven AS ContoVendite, (SELECT Descrizione FROM conti2 WHERE id = @ks_ven) AS NomeContoVendite,
       (SELECT COUNT(*) FROM articoli WHERE ContoVend = @ks_acq AND ContoAcq = @ks_acq AND Abilitato = 1) AS ArticoliDaCorreggere,
       (SELECT COUNT(*) FROM articoli WHERE ContoVend = @ks_acq AND ContoAcq = @ks_acq AND IFNULL(Abilitato, 0) <> 1) AS DisabilitatiNonToccati,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_conti_ok = 1, 'CONTO_VENDITE_PREFLIGHT_OK', 'STOP: conti predefiniti non chiari, non procedere') AS Esito;
```

## 20261231_CONTO_VENDITE_DATI_1A_forward.sql

```sql
-- CONTO-VENDITE-DATI-1A (forward). SOLO DOPO il rilascio del gestionale corretto su tutte le postazioni, coi gestionali chiusi.
-- Negli articoli abilitati col conto acquisti scritto anche nelle vendite rimette il conto vendite predefinito. Nient'altro cambia. 
-- UNICA RIGA DA SCRIVERE: al posto di 0 il numero ArticoliDaCorreggere visto nel preflight di oggi.
SET @ks_articoli_attesi = 0;
-- Mostra ElencoId e ImprontaElenco: copiarli e conservarli, servono soltanto per tornare indietro. Esito atteso: CONTO_VENDITE_FORWARD_OK.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- I due conti si leggono dai conti predefiniti (contidefault): lo script vale solo se sono uno per tipo e diversi fra loro.
SET @ks_acq = (SELECT MIN(ArtAcquisto) FROM contidefault);
SET @ks_ven = (SELECT MIN(ArtVendita) FROM contidefault);
SET @ks_conti_ok = IF((SELECT COUNT(DISTINCT ArtAcquisto) = 1 AND COUNT(DISTINCT ArtVendita) = 1 FROM contidefault) AND @ks_acq > 0 AND @ks_ven > 0 AND @ks_acq <> @ks_ven AND (SELECT COUNT(*) FROM conti2 WHERE id IN (@ks_acq, @ks_ven)) = 2, 1, 0);
SET SESSION group_concat_max_len = 1000000;
SET @ks_elenco = (SELECT GROUP_CONCAT(id ORDER BY id SEPARATOR ',') FROM articoli WHERE ContoVend = @ks_acq AND ContoAcq = @ks_acq AND Abilitato = 1);
SET @ks_trovati = (SELECT COUNT(*) FROM articoli WHERE ContoVend = @ks_acq AND ContoAcq = @ks_acq AND Abilitato = 1);
SELECT @ks_trovati AS ArticoliTrovati, IFNULL(@ks_elenco, '') AS ElencoId, IFNULL(SHA2(@ks_elenco, 256), '') AS ImprontaElenco,
       CASE WHEN @ks_trovati = 0 THEN 'NIENTE DA CORREGGERE: conserva l''elenco della prima volta' WHEN @ks_trovati <> @ks_articoli_attesi THEN 'STOP: numero diverso da quello del preflight, non cambio niente' ELSE 'conserva ElencoId e ImprontaElenco' END AS Nota;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conti_ok = 1 AND @ks_trovati = @ks_articoli_attesi AND LENGTH(@ks_elenco) - LENGTH(REPLACE(@ks_elenco, ',', '')) + 1 = @ks_trovati, 'UPDATE articoli SET ContoVend = @ks_ven WHERE ContoVend = @ks_acq AND ContoAcq = @ks_acq AND Abilitato = 1 AND FIND_IN_SET(id, @ks_elenco) > 0', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONTI_O_NUMERO_ARTICOLI_DIVERSI'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_conti_ok = 1 AND @ks_trovati = @ks_articoli_attesi AND @ks_trovati > 0 AND (SELECT COUNT(*) FROM articoli WHERE FIND_IN_SET(id, @ks_elenco) > 0 AND ContoVend = @ks_ven) = @ks_trovati, 'CONTO_VENDITE_FORWARD_OK', 'STOP: niente e stato corretto adesso') AS Esito,
       (SELECT COUNT(*) FROM articoli WHERE FIND_IN_SET(id, @ks_elenco) > 0 AND ContoVend = @ks_ven) AS ArticoliCorretti;
```

## 20261231_CONTO_VENDITE_DATI_1A_verify.sql

```sql
-- CONTO-VENDITE-DATI-1A (verify, SOLA LETTURA). Rifarlo anche dopo una settimana di lavoro: deve restare 0. Esito atteso: CONTO_VENDITE_VERIFY_OK.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- I due conti si leggono dai conti predefiniti (contidefault): lo script vale solo se sono uno per tipo e diversi fra loro.
SET @ks_acq = (SELECT MIN(ArtAcquisto) FROM contidefault);
SET @ks_ven = (SELECT MIN(ArtVendita) FROM contidefault);
SET @ks_conti_ok = IF((SELECT COUNT(DISTINCT ArtAcquisto) = 1 AND COUNT(DISTINCT ArtVendita) = 1 FROM contidefault) AND @ks_acq > 0 AND @ks_ven > 0 AND @ks_acq <> @ks_ven AND (SELECT COUNT(*) FROM conti2 WHERE id IN (@ks_acq, @ks_ven)) = 2, 1, 0);
SELECT (SELECT COUNT(*) FROM articoli WHERE ContoVend = @ks_acq AND ContoAcq = @ks_acq AND Abilitato = 1) AS AncoraSbagliati_deve_essere_0,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_conti_ok = 1 AND (SELECT COUNT(*) FROM articoli WHERE ContoVend = @ks_acq AND ContoAcq = @ks_acq AND Abilitato = 1) = 0, 'CONTO_VENDITE_VERIFY_OK', 'STOP: ci sono articoli col conto sbagliato') AS Esito;
```

## 20261231_CONTO_VENDITE_DATI_1A_rollback.sql

```sql
-- CONTO-VENDITE-DATI-1A (rollback). Rimette il conto acquisti nelle vendite dei soli articoli dell'elenco: serve soltanto se il commercialista lo chiede.
-- Fra gli apici delle due righe qui sotto incollare ElencoId e ImprontaElenco conservati dal forward. Esito atteso: CONTO_VENDITE_ROLLBACK_OK.
SET @ks_elenco = '';
SET @ks_impronta = '';
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- I due conti si leggono dai conti predefiniti (contidefault): lo script vale solo se sono uno per tipo e diversi fra loro.
SET @ks_acq = (SELECT MIN(ArtAcquisto) FROM contidefault);
SET @ks_ven = (SELECT MIN(ArtVendita) FROM contidefault);
SET @ks_conti_ok = IF((SELECT COUNT(DISTINCT ArtAcquisto) = 1 AND COUNT(DISTINCT ArtVendita) = 1 FROM contidefault) AND @ks_acq > 0 AND @ks_ven > 0 AND @ks_acq <> @ks_ven AND (SELECT COUNT(*) FROM conti2 WHERE id IN (@ks_acq, @ks_ven)) = 2, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conti_ok = 1 AND REGEXP_LIKE(@ks_elenco, '^[0-9]+(,[0-9]+)*$') AND SHA2(@ks_elenco, 256) = @ks_impronta, 'UPDATE articoli SET ContoVend = @ks_acq WHERE ContoVend = @ks_ven AND ContoAcq = @ks_acq AND FIND_IN_SET(id, @ks_elenco) > 0', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ELENCO_O_IMPRONTA_O_CONTI'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT (SELECT COUNT(*) FROM articoli WHERE FIND_IN_SET(id, @ks_elenco) > 0 AND ContoVend = @ks_acq) AS ArticoliRimessi,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_conti_ok = 1 AND SHA2(@ks_elenco, 256) = @ks_impronta AND (SELECT COUNT(*) FROM articoli WHERE FIND_IN_SET(id, @ks_elenco) > 0 AND ContoVend = @ks_acq) > 0, 'CONTO_VENDITE_ROLLBACK_OK', 'STOP: niente e stato rimesso') AS Esito;
```
