# Decisione REGISTRATION-LOGIN-INSERT-1A (L, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Misure di CODE (LAB, sola lettura, 02/12/2026): parametri delle routine `Newlogin.parUltimoIp varchar(15)`, `Newutentiindirizzi.parTelefonoA/parCellulareA/parFaxA varchar(20)`, `parNomeA varchar(50)`, `parZona varchar(50)`, `Newutenti.parInfoNote varchar(250)`; modulo: telefono/cellulare/fax 25, nome e cognome 100, zona 100. `login` con `UltimoIp` oltre 15 caratteri: 0 (nessun IPv6 lungo mai salvato). R20/R21 rossi provano che il parametro troppo lungo da errore (modalita strict della sessione).

| Punto | Esito | Prova |
|---|---|---|
| A transazione unica, commit in `AggiungiUtente` prima di `Return True` | ACCOLTO | gestionale fa lo stesso (frmUtente.vb 383-565, Opus); `NewsletterConfirmationService` apre una sua transazione sulla stessa `conn` (Opus: commit prima) |
| Uscita `createdUserFound = False` con transazione aperta | ACCOLTO (Opus c) | :751; diventa un'eccezione dentro il Try = rollback |
| B lunghezze lato server: nome utente/e-mail 50 | ACCOLTO, ESTESO | + telefono, cellulare, fax 20; nome e cognome 50; zona 50; note 250 (valori normalizzati come si salvano) |
| IP oltre 15 caratteri (IPv6) fa fallire `Newlogin` | ACCOLTO (Opus BLOCCANTE 1) | `NormalizeClientIp`; NULL se vuoto o oltre 15. Allargare il parametro a 45: proposta per Enzo, non necessaria |
| C catch esterno che scrive il log | ACCOLTO con eccezione | `ThreadAbortException` dei redirect esclusa (ChatGPT e Opus) |
| D log senza `ex.Message` | ACCOLTO | messaggio composto (passo, tipo, numero MySQL), eccezione `Nothing` |
| Stato di successo anticipato in `AggiungiLogin` | ACCOLTO come pulizia | tolti `btRegistrati.Visible = False` e le due chiavi di sessione mai valorizzate (Opus: inutili, redirect sempre) |
| `Session("UTENTIID")` al rollback | ACCOLTO | si ripristina il valore precedente (-1 per l'anonimo, Page.master.vb:1713) |
| Reader aperti che bloccano il rollback | ACCOLTO | `Using` sui due reader dentro la transazione |
| Oracolo incompleto (indirizzo, tabelle, stessa sessione, privacy) | ACCOLTO | R19 con tutte le tabelle e newsletter spuntata, R19p log, R19c stessa sessione, R22 guasto indirizzo, R23 telefono 21 |
| Allineare `MaxLength` in `registrazione.aspx` | RIMANDATO | il controllo server con messaggio basta; la pagina serve anche al cliente collegato (modifica) |
| Commit con esito indeterminato | DICHIARATO | raro, log del passo `commit` |
| Accessibilita/focus del messaggio | RIMANDATO | messaggio nella stessa etichetta di oggi |
| Fatto 3 «bloccato per sempre» | CONFERMATO | stesso CF/P.IVA = `tError` (:563-581); R19b usava un CF nuovo |

Piano: `registrazione.aspx.vb` solo. Test: `Tools/Test-NewsletterRegistration.ps1` (R19, R19p, R19c, R20, R20b, R21, R21b, R22, R23), visti rossi sul codice attuale.
Mutazioni (3-5): commit prima di `AggiungiLogin`; Catch rimesso in `AggiungiUtenteIndirizzo`; controllo telefono tolto; `ex.Message` nel log; IP senza tetto 15 (controllo del sorgente).
Successo: tutti i casi verdi, C99 verde, test correlati (EmailChangePassword, CredentialsOldPassword, AuthEmailUnique) verdi, precompilazione sulla copia pulita.
Limiti: IPv6 non provabile dal LAB (solo 127.0.0.1): controllo del sorgente; i 39 clienti senza accesso restano (PO/Enzo); nessun database toccato.
Gate di certezza: PASS (nessun punto aperto che una misura possa ridurre; nessuna decisione PO necessaria: l'errore dell'indirizzo che blocca la registrazione e il comportamento del gestionale).
