# Decisione REGISTRATION-EMAIL-TRIM-1A (livello L; ChatGPT xhigh, revisore Opus keepstore-revisore, esecutore Opus 5.5)

Base frontend-rebuild b2f8c34d, branch task/registration-email-trim-1a. Richiesta del PO: «procedi» (prossimo task in coda dal registro).

## Fatti misurati
1. `ControllaEmail` cercava l'e-mail come digitata (`?Email = tbEmail.Text`), le scritture la salvano con `Trim.ToLower`; la colonna e `utf8mb4_0900_ai_ci` NO PAD: uno spazio iniziale o finale scavalcava il controllo «Email già esistente» (le maiuscole no). Il validatore di formato (`RegularExpressionValidator3`, `registrazione.aspx:754`) ammette spazi ai lati (`[\s]*`); il confronto con «conferma email» non toglie gli spazi (reflection), quindi servivano gli spazi in entrambi i campi.
2. Difetto piu grave trovato dai revisori e misurato: il comando `cmd` e un campo unico della pagina; `ControllaUser` aggiunge `?aziendaId` e `?Piva`, `ControllaPIVA` aggiungeva un secondo `?Piva`; `MySql.Data 8.0.33` rifiuta il nome doppio anche dopo `Dispose()` («Parameter '?Piva' has already been defined») e il `Catch` vuoto del pulsante lo nascondeva: **chi compilava la P.IVA non si registrava e non vedeva nessun messaggio** (sito LAB: pagina 200, nessun utente ne login). Non si sa da quando il sito pubblicato abbia questo codice (consegna server sospesa).
3. `web.config`: cultura fissa `it-IT`. LAB: 7 e-mail di login con spazi ai lati (solo spazi ordinari), 95 gruppi di e-mail doppie nella stessa azienda gia esistenti, nessuno dovuto agli spazi (altre vie: gestionale o storico).

## Punti
1. Comando condiviso (entrambi BLOCCANTE): ACCOLTO: `cmd.Parameters.Clear()` all'inizio di `ControllaPIVA` e `ControllaEmail`, azienda come parametro `?aziendaId`. Correzione del ramo P.IVA inclusa: stessa famiglia di meccanismi (comando condiviso nella catena dei controlli dei doppioni).
2. Normalizzazione: ACCOLTO: funzione unica `RegistrationEmail()` = `tbEmail.Text.Trim.ToLower` (trasformazione storica, cultura fissa: nessun indirizzo cambia), usata dal controllo e dalle scritture `Newutenti`, `Newlogin`, newsletter. SCARTATO `ToLowerInvariant` (cambierebbe il dato rispetto al passato).
3. Query: `TRIM(Email)=?Email` (nessun indice su email da perdere); trova anche le vecchie e-mail con spazi.
4. `AggiornaDati` (scritture grezze): SCARTATO, codice senza chiamanti. Falso successo di `AggiungiLogin` (Catch interno): RIMANDATO, altro meccanismo; il test controlla utente E login.
5. Unicita completa (gara fra due registrazioni, cambio e-mail in «Dati account», vincolo nel database dopo la bonifica dei doppioni): resta ad AUTH-EMAIL-UNIQUE-1A.

## Prove
`Tools/Test-NewsletterRegistration.ps1`: S10-S12 sul sorgente, 7 mutazioni nuove (16 in tutto) uccise; sul sito LAB R11-R16: doppione con spazi ai lati, in maiuscolo, contro un indirizzo vecchio salvato con spazio finale, e da un'azienda con P.IVA -> «Email già esistente!» e nessun account; e-mail nuova con spazi e maiuscole salvata pulita e minuscola (confronto binario); azienda con P.IVA registrata. Rossi prima della correzione R11b, R13, R15, R16. Limiti: il LAB risponde a una sola azienda (filtro per azienda provato solo sul sorgente); le e-mail doppie esistenti restano.
