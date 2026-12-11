# Decisione MACHINEKEY-NEW-SITE-1A (copia di .ai-review)


Livello: **L** (alzato da M: la chiave protegge i gettoni di checkout `carrello.aspx.vb:1017`, PayPal `PayPalPayFirst.vb:470` e conferma ordine; ChatGPT e Opus concordi). ChatGPT xhigh, revisore Opus, esecutore Opus 5.5.

## Punti
- ACCOLTO (ChatGPT e Opus, BLOCCANTE) `CREATA` va aggiunta in tutti e tre i punti: il ramo in `Get-Plan` e gli elenchi della prova su copia e di `$todo` (S:217, S:224). Senza, lo script dice «Niente da cambiare».
- ACCOLTO (Opus, BLOCCANTE) `web.config` scritto solo se `NewWebText` non e `$null`: `Get-Bytes` trasforma `$null` in vuoto e svuoterebbe il `web.config` (S:54, S:241).
- ACCOLTO il ramo solo con `-SitePath` (`$Target.Explicit`); con `-AllIisSites` da solo resta STOP; con le due opzioni insieme vale l'esplicito (deduplicazione S:68-77), provato.
- ACCOLTO (ChatGPT BLOCCANTE, Opus CONSIGLIATO) permessi: ogni `machineKey.config` creato prende la DACL del `web.config` del sito (SDDL, verificata dopo), con temporaneo `ks-tmp-<guid>.config`, come in `Set-KeepStoreConnectionStringsFile.ps1:166-178`. Vale anche per le azioni gia esistenti (stesso file, stessa regola).
- ACCOLTO (entrambi, CONSIGLIATO) ripristino di `CREATA`: non riscrive il `web.config`; cancella il file solo se .NET legge dal sito le stesse impronte del manifest, altrimenti STOP; cancellazione con `-ErrorAction Stop` (niente `RIPRISTINATO` falso).
- ACCOLTO (Opus c.2) la riga `CREATA` avvisa: «chiave nuova: se il sito era gia in uso, i clienti collegati devono rientrare».
- ACCOLTO temporaneo con estensione `.config` anche per la sostituzione del `web.config` (OPZIONALE, costo nullo).
- CHIUSO con misura (Opus c.1): con `<connectionStrings configSource>` e file assente, .NET 4.8 (PowerShell 5.1) legge comunque la `machineKey` dal file (`READ_OK len=128`): nessun falso errore. Il test di prova usa il `web.config` con entrambi i riferimenti.
- SCARTATO `-cne` al posto di `-ne` sul nome (Opus OPZIONALE): su NTFS il nome con maiuscole diverse e lo stesso file; cambierebbe in STOP casi oggi validi.
- RIMANDATO (Opus c.3, PO facoltativo) avviso se la chiave coincide con quella di un altro sito IIS: la procedura dice di non copiare mai `machineKey.config`.
- NON VERIFICABILE qui: ripresa di IIS dopo una richiesta gia fallita; la procedura dice di aprire il sito solo dopo lo script (o riciclare il pool).

## Piano
1. `Get-Plan`: riferimento esatto + file assente + `Explicit` -> `CREATA` (`FileText` chiave nuova, `NewWebText = $null`); altrimenti STOP come oggi.
2. Elenchi azioni con `CREATA`; scrittura del `web.config` condizionata; `Write-NewFile` con DACL; `Write-Atomic` del `web.config` con temporaneo `.config`.
3. `-Restore` per `CREATA` come sopra.
4. Test sezione 11 (gia rossa): simulazione, creazione, byte del `web.config` invariati, `GIA FATTO`, chiavi diverse fra due siti, `-AllIisSites` STOP, combinato, permessi uguali al `web.config` (con ACE esplicita sul `web.config` assente sulla cartella), ripristino che cancella, ripristino rifiutato con file cambiato.

## Mutazioni (devono diventare rosse)
m1 `CREATA` tolta da `$todo`; m2 condizione su `NewWebText` tolta; m3 `CREATA` anche senza `Explicit`; m4 nessuna copia della DACL; m5 ripristino senza controllo delle impronte.

## Successo e limiti
Successo: test 100% verde, mutazioni rosse, CI verde. Limiti: nessuna prova su IIS reale; il controllo di stesso database fra siti resta nell'altro script e nella procedura.
