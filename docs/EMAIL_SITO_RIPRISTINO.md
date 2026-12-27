# Rimettere in funzione le e-mail del sito

**Causa.** Il sito lega la password della posta all'indirizzo e alla porta del database. Col passaggio al nuovo MySQL la porta e' cambiata: la password salvata non vale piu' e il sito non spedisce nessuna e-mail.

**Esito (27/12/2026).** Causa confermata sul server; password rimessa dal PO per taikun e webaffare, prove da «Contattaci» arrivate a entrambi i negozi.

## 1. Controllo (sola lettura, un minuto)
1. Copia la cartella `KeepStoreEmail` sul server, in `C:\KeepStoreEmail`.
2. Apri PowerShell **come Amministratore** sul server e incolla:

   powershell -NoProfile -ExecutionPolicy RemoteSigned -File C:\KeepStoreEmail\Controlla-Email.ps1

3. Manda il risultato a Claude: non contiene password, utenti o indirizzi e-mail.

## 2. Ripristino (un negozio alla volta)
1. Il controllo stampa sotto ogni negozio il comando «RIPRISTINO, passo 1». Incollalo: chiede due volte la password della casella di posta di quel negozio e non la mostra.
2. Alla fine stampa `CREDENTIAL_REFERENCE=dpapi-v1:...`. Copia solo la parte da `dpapi-v1` in poi (non e' la password).
3. In SQLyog, su `taikun` come `ks_taikun`, apri `AGGANCIA-PASSWORD.sql`: metti il numero dell'azienda, incolla il riferimento al posto di `INCOLLA_QUI`, esegui tutto. Deve finire con `EMAIL_RIFERIMENTO_OK`.
4. Prova: dal sito usa «Contattaci» e «Password dimenticata». Le e-mail devono arrivare.

Se il controllo dice «NON forzare», fermati e manda il risultato.

La password non va mai scritta in chat, in SQLyog o in un file.

## Come si ricompone la cartella `KeepStoreEmail`

`Controlla-Email.ps1` = `Tools/Get-KeepStoreEmailStatus.ps1`. Sottocartella `Tools`: `Set-EmailTransportCredential.ps1`, `Import-KeepStoreConfigurationReader.ps1`, `KeepStoreConfigurationReader.vb`. Sottocartella `bin`: `MySql.Data.dll` e le sue dipendenze, da `Bin`.

## `AGGANCIA-PASSWORD.sql`

Su `taikun` come `ks_taikun`, con «Halt on error». Provato sul LAB in una transazione annullata: caso giusto, e fermo con riferimento, azienda, database o account sbagliati.

```sql
-- EMAIL-SITO-1A: aggancia al negozio la password della posta appena inserita sul server. Solo su taikun, collegato come ks_taikun.
-- Cambia UNA colonna di UNA riga. Il riferimento non e la password. In SQLyog attivare Halt on error.
-- PARAMETRI
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_azienda_id = 1;
SET @ks_riferimento = 'INCOLLA_QUI';

SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_righe = (SELECT COUNT(*) FROM aziende_email_transport WHERE AziendeId = @ks_azienda_id AND Purpose = 'TRANSACTIONAL');
SET @ks_valido = IF(@ks_righe = 1 AND REGEXP_LIKE(@ks_riferimento, CONCAT('^dpapi-v1:[0-9a-f]{64}:', @ks_azienda_id, ':TRANSACTIONAL:[0-9a-f]{32}$'), 'c'), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_valido = 1, 'UPDATE aziende_email_transport SET CredentialReference = @ks_riferimento WHERE AziendeId = @ks_azienda_id AND Purpose = ''TRANSACTIONAL''', 'SELECT * FROM information_schema.KEEPSTORE_STOP_RIFERIMENTO_O_AZIENDA_NON_VALIDI'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SELECT t.AziendeId, a.url1 AS Negozio, t.Enabled AS Acceso, t.VerificationStatus AS Stato,
       IF(CAST(t.CredentialReference AS BINARY) = CAST(@ks_riferimento AS BINARY) AND t.Enabled = 1 AND t.VerificationStatus = 'VERIFIED', 'EMAIL_RIFERIMENTO_OK', 'STOP: mandare il risultato a Claude') AS Esito
FROM aziende_email_transport t JOIN aziende a ON a.id = t.AziendeId WHERE t.AziendeId = @ks_azienda_id AND t.Purpose = 'TRANSACTIONAL';
SET @ks_s = NULL;
```
