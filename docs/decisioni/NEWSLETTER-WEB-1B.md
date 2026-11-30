# Decisione NEWSLETTER-WEB-1B (livello L; ChatGPT xhigh, revisore Opus keepstore-revisore, esecutore Opus 5.5)

Base frontend-rebuild 5e04363d, branch task/newsletter-web-1b. Decisioni del PO: casella vuota = iscritto come oggi (30/11/2026); casella spuntata = iscrizione esplicita con consenso, reiscrive (29/11/2026).

## Punti (verificati sul codice e sul LAB)
1. Comando condiviso (Opus BLOCCANTE): CONFERMATO `registrazione.aspx.vb:12-13` campi di pagina; `AggiungiLogin` `:951-983` Catch vuoto prima di `Parameters.Clear()` (e fa `cmd.Dispose()`). ACCOLTO: comando LOCALE `Using New MySqlCommand("NewsletterImposta", conn)`, parametri tipizzati, `parRetVal` Output, successo solo con Id > 0.
2. Log (entrambi BLOCCANTE): CONFERMATO `KeepStoreLog.vb:111` scrive `ex.Message`, `:119` `ex.ToString()` al trace; nessun `Warn`. ACCOLTO: `KeepStoreLog.Info("registrazione-newsletter", "result=<ok|rejected|failed> code=<numero MySQL o nome del tipo>")`, mai l'eccezione ne l'e-mail.
3. Esito parziale (ChatGPT BLOCCANTE, Opus CONSIGLIATO): CONFERMATO (routine `:157-166` con autocommit; tabelle InnoDB misurate sul LAB, `@@autocommit = 1`). ACCOLTO: transazione locale `conn.BeginTransaction()` attorno alla sola CALL, Commit solo con Id > 0, Rollback altrimenti e nel Catch. Prova: guasto iniettato sul LAB (ricalcolo che fallisce solo dopo l'iscrizione esplicita) -> nessun consenso rimasto, account creato.
4. Regex e-mail discordanti: CONFERMATO (`registrazione.aspx:754` vs `NewsletterEmail`). ACCOLTO senza duplicare la regola nel web: -1 = `result=rejected`, account creato. Prova R09 (`@example.t1`).
5. AggiungiUtente = True anche senza login: CONFERMATO, preesistente; SCARTATO dal perimetro, dichiarato.
6. Test cookie: CONFERMATO; ACCOLTO: riga `Page.master` tolta da `Test-CookieCatalog.ps1`; voce del catalogo `showPopup` sola (nome mostrato nella pagina privacy); assenza controllata dal nuovo test (Opus: controllo del catalogo tautologico).
7. Guida di Enzo riga 24 inesatta su IscrittoDiretto: CONFERMATO; ACCOLTO (manifest).
8. Origine resta 'utenti' (trigger prima, `ON DUPLICATE KEY UPDATE Id = Id`): CONFERMATO (`Test-NewsletterDb.ps1:101-102`). RIMANDATO: provenienza = consenso + data; cambiare la routine e un task del database (in coda).
9. EXECUTE dell'account web su `NewsletterImposta` su `taikun`: NON VERIFICABILE da qui; prerequisito di pubblicazione; senza, l'account si crea e il log dice `failed code=1370`.
10. Finestra: helper privati dell'IIFE (CONFERMATO), `Test-HeadingLevels` esclude `.modal` (CONFERMATO). Esc globale che toglieva tutti gli sfondi: tolto con lo script; Bootstrap chiude da solo le finestre (verifica nel browser OPZIONALE). Ancora di `Test-FocusVisible.ps1:54` diventa «finestra assente», fixture dichiarata sintetica.
11. Indirizzi preesistenti senza casella: consenso e disiscrizione INVARIATI (R05, R08 nuova), fixture senza login.
12. Abuso (spazio iniziale che scavalca `ControllaEmail`, cliente solo da gestionale), «ConsensoVerificato» senza verifica dell'indirizzo, informativa privacy per azienda: fuori perimetro, decisione del PO gia presa sulla reiscrizione; in coda NEWSLETTER-DOUBLE-OPTIN-1A e REGISTRATION-EMAIL-TRIM-1A, segnalati al PO.

## Piano e manifest
`registrazione.aspx` (casella in PnlPrivacy, label associata), `registrazione.aspx.vb` (Sub `RegisterNewsletterConsent(companyId, email)` chiamata dopo `AggiungiUtente` riuscito e prima dell'e-mail; `AggiungiUtente` espone azienda ed e-mail usate), `Page.master` (finestra e script tolti), `App_Code/KeepStoreCookieCatalog.vb`, `Tools/Test-CookieCatalog.ps1`, `Tools/Test-FocusVisible.ps1`, nuovo `Tools/Test-NewsletterRegistration.ps1`, `docs/NEWSLETTER_GESTIONALE_ENZO.md`, documenti.

## Oracolo e mutazioni
Test-NewsletterRegistration: sorgente (S01-S08) + LAB reale (R01 casella, R02 HOME, R03 spuntata = consenso, R04 vuota = come oggi, R05 disiscritto resta, R06 reiscrive, R07 routine assente = account creato, R08 consenso gia verificato invariato, R09 e-mail rifiutata dalla routine = account creato e log senza e-mail, R10 guasto dopo l'iscrizione = rollback). Mutazioni sorgente M01-M09 + comportamentali sul LAB: senza transazione (R10 rosso), chiamata su `cmd` condiviso, log con l'eccezione.
Criterio: tutto verde anche su worktree pulito; test correlati (CookieCatalog, FocusVisible, HeadingLevels, RegistrationFormContinuity, CredentialsOldPassword) verdi. Limiti: SOURCE non pubblicato; altri database senza routine finche Enzo non allinea; EXECUTE su `taikun` da verificare alla pubblicazione.
