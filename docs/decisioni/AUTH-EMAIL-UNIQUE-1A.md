# Decisione AUTH-EMAIL-UNIQUE-1A (L; ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Base d65b6672, branch task/auth-email-unique-1a. Misure di CODE: `vlogin` = `login LEFT JOIN utenti ...` senza filtro (anche gli account disabilitati occupano l'indirizzo); `web.config:100` sessione InProc predefinita (stessa sessione serializzata: la gara vera e fra due sessioni o due siti IIS sullo stesso database).

## Punti
1. Controllo solo su `login.email` (Opus BLOCCANTE, caso `login.email` NULL e `utenti.Email` = e): ACCOLTO. Controllo unico in `App_Code/KeepStoreEmailUniqueness.vb`: `login JOIN utenti` per `u.AziendeId`, indirizzo = `TRIM(COALESCE(NULLIF(TRIM(l.email),''), u.Email))` (la stessa regola della lettura del profilo), `l.id <> escluso`. Usato da registrazione e cambio e-mail.
2. Blocco che resta nel pool (Opus BLOCCANTE): ACCOLTO. `GET_LOCK(CONCAT('ks-email-', azienda, '-', MD5(DATABASE())), 5)` solo con risultato 1 (NULL o 0 = «riprova»), sulla connessione che controlla e scrive, aperta con `Pooling=False`; `RELEASE_LOCK` esplicito; chiudere la connessione libera comunque il blocco.
3. Ordine nel cambio e-mail (entrambi): ACCOLTO: blocco, `Reserve`, UPDATE con password, `Fail`/`Succeed`, poi controllo dell'indirizzo («gia usato da un altro account» solo a chi ha dato la password giusta), login, revoca codici, commit, rilascio.
4. Rilascio in registrazione prima di newsletter e SMTP (entrambi CONSIGLIATO): ACCOLTO: subito dopo `AggiungiUtente`, piu il `Finally` come rete.
5. Scrittura nascosta con indirizzo invariato (ChatGPT BLOCCANTE, Opus CONSIGLIATO): ACCOLTO: senza cambio, `utenti.Email` e `login.email` restano come sono (`IF(@EmailChanged = 1, @Email, colonna)`).
6. Nuovo indirizzo in minuscolo senza spazi come in registrazione: ACCOLTO (solo il nuovo, nessuna bonifica).
7. `AggiungiLogin` che ingoia gli errori: RIMANDATO (altro meccanismo, task in coda). Gestionale e 95 gruppi storici: limite dichiarato.

## Manifest
`App_Code/KeepStoreEmailUniqueness.vb` (nuovo), `registrazione.aspx.vb`, `my-account-edit.aspx.vb`, `Tools/Test-AuthEmailUnique.ps1` (nuovo), registro, Masterplan, decisione; AGENTS.md (regola del PO 02/12 sul consumo di token) e riga del registro di NEWSLETTER-ORIGIN-1A (#727, applicato su taikun).

## Oracolo e mutazioni
Sorgente: query unica con COALESCE e azienda; blocco con MD5(DATABASE()); Pooling=False; ordine nel cambio e-mail. LAB (classe compilata contro il database): indirizzo occupato via `login.email` e via `utenti.Email` con `login.email` NULL, altra azienda libera, se stesso escluso; blocco preso da una sessione => la seconda riceve «riprova»; dopo `Close` il blocco e libero. Sito LAB: registrazione con indirizzo di un account con `login.email` NULL => rifiutata (rosso prima); cambio e-mail verso indirizzo altrui => rifiutato; salvataggio senza cambio non scrive `login.email`. Mutazioni (4): senza COALESCE, senza azienda, senza `id <>`, rilascio tolto con pool attivo.
Gate di certezza: PASS.
