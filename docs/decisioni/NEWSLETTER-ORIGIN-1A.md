# Decisione NEWSLETTER-ORIGIN-1A (livello L; ChatGPT xhigh, revisore Opus keepstore-revisore, esecutore Opus 5.5)

Base frontend-rebuild 201ea53e, branch task/newsletter-origin-1a. Richiesta del PO: «Sì, procedi» (task in coda nel registro).

## Fatti verificati da CODE
1. `NewsletterImposta` scrive l'origine solo alla nascita della riga (`NEWSLETTER_DB_SCRIPTS.md:157`, `ON DUPLICATE KEY UPDATE Id = Id`); la riga di un cliente nasce dal trigger con `utenti` (`:136`): il consenso confermato via e-mail o dato dal gestionale non dice da dove viene.
2. Il controllo -5 di `NewsletterConfermaEsegui` usa `DataModifica` ed e valutato PRIMA della CALL (`NEWSLETTER_OPTIN_DB_SCRIPTS.md:130-135`).
3. Gestionale: `KeepStoreRepo` locale nessun riferimento a `newsletter_iscritti`/`vnewsletter`/`NewsletterImposta`; `KeepStoreRepository2` ultimo commit 12/08/2025 (prima della tabella, 29/11/2026; ricerca nel codice non indicizzata). Programma di allineamento: aggiunge una colonna nella stessa posizione (`SchemaComparer.cs:150-159`) e propone anche i DROP di colonne solo in destinazione (`:171-176`).
4. Il verify di OWNER controlla 10 oggetti con `DEFINER = CURRENT_USER()` (`NEWSLETTER_OWNER_DB_SCRIPTS.md:401-410`); OWNER ricrea la routine con il testo TABLE-1A e la vista con colonne esplicite (`:347-351`); `CREATE PROCEDURE` non si puo preparare (1295): OWNER non puo scegliere fra due testi.

## Punti
1. Colonna `OrigineConsenso` varchar(30) ascii_general_ci NULL in coda, `ALGORITHM=INSTANT` (entrambi): ACCOLTO. `Origine` resta «dove e nata la riga».
2. Stesso UPDATE di `DataConsenso`, origine normalizzata UNA volta in una variabile per INSERT e UPDATE (Opus): ACCOLTO.
3. Recupero storico (entrambi BLOCCANTE: attribuzione errata, `DataModifica` -> falso -5): ACCOLTO, nessun recupero; NULL = «provenienza non nota».
4. Rollback (entrambi BLOCCANTE): ACCOLTA la routine compatibile di Opus: testo TABLE-1A + `OrigineConsenso = IF(parConsenso = 1, NULL, OrigineConsenso)`; colonna e vista restano (nessun dato perso ne falso; nessun DROP propagato dal programma di Enzo).
5. Ordine con OWNER (Opus BLOCCANTE, ChatGPT D): ACCOLTO: preflight e forward accettano solo 10 oggetti dell'utente collegato, corpo di `NewsletterImposta` visibile con impronta TABLE-1A, ORIGIN o ROLLBACK; impostazioni copiate da `NewsletterRicalcola`. OWNER non cambia: nota «dopo ORIGIN non si riesegue». Ordine: TABLE -> VIEWS -> OWNER -> (OPTIN) -> ORIGIN.
6. Vista (entrambi): ACCOLTO: `vnewsletter_iscritti` ricreata con `n.OrigineConsenso` in coda; il preflight accetta solo le colonne della vista OWNER (con o senza il campo nuovo).
7. Ripresa dopo il DROP della routine: flag `@KeepStoreRepairNewsletterOrigin = 1` (come OWNER); permessi `EXECUTE` persi alla ricreazione: avviso nella guida (account del sito e del gestionale).
8. Verify: `OrigineConsenso` valorizzata solo con `ConsensoVerificato = 1` (Opus OPZIONALE): ACCOLTO.
9. Origine oltre 30 caratteri in modalita strict (ChatGPT): SCARTATO: comportamento invariato, i chiamanti passano costanti brevi o la colonna varchar(30) della richiesta.
10. Sufficienza giuridica (art. 7.1): NON VERIFICABILE sul codice, decisione del PO; il campo e uno strumento, la prova web resta in `newsletter_conferme`.

## Manifest
`docs/NEWSLETTER_ORIGIN_DB_SCRIPTS.md` (nuovo: preflight, forward, verify, rollback), `Tools/Test-NewsletterOriginDb.ps1` (nuovo), nota in `docs/NEWSLETTER_OWNER_DB_SCRIPTS.md`, `docs/NEWSLETTER_GESTIONALE_ENZO.md` (Appendice A, permessi), registro, decisione, Masterplan. Nessun file ASPX/VB.

## Oracolo e mutazioni
LAB con TABLE + VIEWS + OPTIN veri. ROSSO prima: colonna aggiunta a mano + routine vecchia, percorso vero Richiedi/Esegui -> `OrigineConsenso` NULL. Dopo: web -> `registrazione_web` con Origine `utenti`; gestionale su riga `import_utenti`; senza consenso e disiscrizione invariati; secondo consenso sovrascrive; origine vuota -> `gestionale`; indirizzo senza cliente -> Origine e OrigineConsenso uguali; rifiuti -1/-2/-3/-5 invariati; altra azienda invariata; trigger non toccano; firma e registro parametri invariati; vista = tabella. Rieseguito, ripresa dopo ogni passo, riparazione col flag, arresti senza scrivere (corpo diverso, colonna di tipo diverso, vista diversa), verify, rollback (consenso -> NULL) e forward di nuovo. Mutazioni: aggiornamento senza condizione, nel ramo disiscrizione, `Origine` sovrascritta, colonna NOT NULL, preflight senza impronta, vista non aggiornata, rollback con il testo TABLE-1A. Limiti: un solo account sul LAB (controllo del proprietario non falsificabile), log binario spento; applicazione su `taikun` del PO come `ks_taikun`. Gate di certezza: PASS (punti aperti: solo decisioni del PO o misure su `taikun`).
