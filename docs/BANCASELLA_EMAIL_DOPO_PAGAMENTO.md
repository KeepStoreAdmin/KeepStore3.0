# Carta: la conferma d'ordine parte solo a pagamento riuscito (BANCASELLA-EMAIL-AFTER-PAYMENT-1A)

Scelta del PO del 16/12/2026 («Troppo complesso e costoso. Quindi trova un sistema con un giusto compromesso, e chiusiamo»), al posto del progetto [pay-first Banca Sella](BANCASELLA_PAY_FIRST_DESIGN.md), che resta sospeso. Nessun costo bancario, nessun secondo codice esercente, nessuna tabella nuova.

## Che cosa fa

- Sul metodo di pagamento «carta» il campo `InviaEmailOrdinePrimaPagamento` decide. **1 (com'e oggi):** la conferma d'ordine parte appena si crea l'ordine. **0:** non parte alla creazione; parte **una sola volta**, a voi (copia del negozio) e al cliente, quando la banca conferma il pagamento.
- L'ordine **nasce comunque** nel gestionale prima del pagamento, come oggi. Si prepara solo se risulta pagato. Se il cliente non paga, l'ordine resta «non pagato»: puo riprovare con «Paga adesso», oppure lo annullate.
- PayPal, bonifico, contrassegno, preventivi: invariati.

## Limiti accettati

- Un incasso diverso da quello atteso (importo o valuta) non invia nessuna e-mail: resta «da verificare» nel gestionale e nel pannello della banca.
- Se segnate voi «pagato» dal gestionale, il sito non invia nulla.
- Gli ordini con carta aperti al momento dell'attivazione possono ricevere la conferma due volte.
- Un solo tentativo di invio, come oggi: se la posta non risponde, la conferma non si ripete.
- La copia al negozio arriva solo se il profilo di posta ha l'indirizzo di risposta, come oggi.

## Attivazione, in ordine

1. **Pubblicare sul server, ma non solo i file di questo task.** I suoi sono `App_Code/KeepStoreCardOrderEmailPolicy.vb`, `App_Code/KeepStoreCardOrderEmail.vb`, `App_Code/PayPalPayFirstOrderEmail.vb`, `ordine.aspx.vb`, `BancaSella/comunication.aspx.vb`, e **non bastano**: dipendono da file di lavori non ancora pubblicati (per esempio `App_Code/OrderConfirmationEmail.vb` di `PAYPAL-PAYFIRST-EMAIL-SERVER-1A` e i file di `BANCASELLA-ATTEMPTS-1A`, che hanno prima il loro script). Copiati da soli il sito puo non compilare piu. L'elenco completo si calcola confrontando il server con GitHub (`Tools/Get-KeepStoreReleaseManifest.ps1`) prima di copiare. L'applicazione si riavvia (sessioni perse). Finche il campo resta 1 non cambia nulla.
2. **Controllo obbligatorio:** un pagamento con carta recente deve risultare «pagato» nel gestionale **senza che l'abbiate segnato voi**. Se non succede, la notifica della banca non arriva: non mettere il campo a 0, perche la conferma non partirebbe mai.
3. Eseguire gli script qui sotto su `taikun` collegati come `ks_taikun` (in SQLyog attivare «Halt Execution of Queries on Error»). Prima il preflight; poi l'attivazione, scrivendo in testa il numero dell'azienda letto nel preflight. Gli altri database li allinea Enzo (il campo e un dato, non struttura).

## 20261216_BANCASELLA_EMAIL_DOPO_PAGAMENTO_preflight.sql

```sql
-- BANCASELLA-EMAIL-AFTER-PAYMENT-1A (preflight, SOLA LETTURA). Nessuna istruzione USE.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT id, AziendeID, Descrizione, InviaEmailOrdinePrimaPagamento FROM pagamentitipo WHERE OnLine = 3 ORDER BY AziendeID, id', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = NULL;
```

## 20261216_BANCASELLA_EMAIL_DOPO_PAGAMENTO_attiva.sql

```sql
-- BANCASELLA-EMAIL-AFTER-PAYMENT-1A (attivazione: conferma solo a pagamento riuscito, per la carta di UNA azienda). Ripetibile.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- PARAMETRO: numero dell'azienda (colonna AziendeID del preflight). Con 0 non cambia nulla.
SET @ks_azienda_id = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'UPDATE pagamentitipo SET InviaEmailOrdinePrimaPagamento = 0 WHERE OnLine = 3 AND AziendeID = @ks_azienda_id', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT id, AziendeID, Descrizione, InviaEmailOrdinePrimaPagamento FROM pagamentitipo WHERE OnLine = 3 AND AziendeID = @ks_azienda_id;
SET @ks_s = NULL;
```

## 20261216_BANCASELLA_EMAIL_DOPO_PAGAMENTO_ritorno.sql

```sql
-- BANCASELLA-EMAIL-AFTER-PAYMENT-1A (ritorno: la conferma torna a partire alla creazione). Ripetibile.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- PARAMETRO: numero dell'azienda. Con 0 non cambia nulla.
SET @ks_azienda_id = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'UPDATE pagamentitipo SET InviaEmailOrdinePrimaPagamento = 1 WHERE OnLine = 3 AND AziendeID = @ks_azienda_id', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT id, AziendeID, Descrizione, InviaEmailOrdinePrimaPagamento FROM pagamentitipo WHERE OnLine = 3 AND AziendeID = @ks_azienda_id;
SET @ks_s = NULL;
```
