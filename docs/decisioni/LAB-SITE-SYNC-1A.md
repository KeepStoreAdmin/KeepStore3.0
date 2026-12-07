# Decisione LAB-SITE-SYNC-1A: il sito LAB torna uguale alla stable, con copia di sicurezza e ripristino (M)

livello M | ChatGPT xhigh eseguita | revisore Opus eseguito | esecutore Opus 5.5 high

## Fatti decisivi (misurati, stable c89d762c)
- Oggi `registrazione.aspx` del LAB va in errore interno (`302 -> /InternalError.htm`): la pagina e gia quella della stable ma mancano `KeepStoreEmailUniqueness`, `KeepStoreClientIpFit` e `NewsletterConfirmationService` in `App_Code` (Opus, verificato). Un ripristino riporta a questo stato rotto.
- File di codice presenti solo nel LAB, ritirati dalla stable: 40 (`06-lab-only-code.txt`), di cui 3 in `App_Code`. `search-suggest.ashx` dipende da `App_Code/SearchSuggest.vb`; `rettificaMagazzino.aspx` e `test.aspx` rispondono ancora.
- Il `web.config` del LAB registra soltanto `KeepStoreHardeningModule` e `StorefrontSeoEndpointHandler`, presenti nella stable; non ha `configSource` (misura senza stamparne il contenuto). Nessun collegamento (reparse point) sotto il sito.
- Routine della stable assenti nel database LAB: solo `NewsletterConferma*` (registrazione: errore catturato, `registrazione.aspx.vb:847-862`). Le tabelle `export_*` ci sono (ChatGPT smentito). Mancano `login_attempt_limits`, `newsletter_*`, `vetrina_interna_chiavi` e `aziende_tiktok_pixel`, ma si degrada senza errore (Opus, file:riga verificati).

## Punti
- Quarantena dei file solo-LAB (ChatGPT BLOCCANTE, Opus CONSIGLIATO): ACCOLTO. Vanno nella copia di sicurezza tutti i file solo-LAB `.vb .aspx .ashx .asmx .ascx .master .asax .svc .cs` e quelli di `App_WebReferences`. Mai `Bin/`, `App_Data/`, `aspnet_client/`, risorse grafiche, JS e CSS.
- Copia interrotta e richieste a meta (ChatGPT BLOCCANTE): ACCOLTO.
  - Il manifest si scrive prima della prima scrittura.
  - Copie di sicurezza verificate per SHA-256.
  - `App_Offline.htm` durante `-Apply` e `-Restore`, in `try/finally`, senza riavviare IIS.
  - Ripristino file per file: se il file e «prima» si salta, se e «dopo» si ripristina, altrimenti ci si ferma.
  - Si puo rilanciare `-Apply`.
- Collegamenti nel percorso (ChatGPT BLOCCANTE): ACCOLTO. Si rifiuta se la radice o una cartella da scrivere e un reparse point.
- Guardia della destinazione e motore testabile: ACCOLTO.
  - Il LAB vero richiede il percorso esatto e il nome dello schema LAB nel `web.config` (mai stampato).
  - Un sito di prova richiede `-TestSite`, una cartella sotto la temp di sistema e un file marcatore.
- Sorgente: ACCOLTO.
  - I file inclusi della copia di lavoro devono essere uguali a `HEAD`, altrimenti ci si ferma.
  - Nel manifest: SHA completo, versione dello strumento, impronta del sito.
  - Un lucchetto `CreateNew` impedisce due esecuzioni insieme.
- Worktree o junction come alternativa: SCARTATO. Cambierebbe il percorso del sito in IIS, fuori mandato.
- C, tabelle e routine mancanti: ACCOLTO con limite dichiarato. Feed con token valido (503) e conferma newsletter restano non provabili sul LAB. Si apre la riga LAB-DB-SYNC-1A.
- D, quattro test: ChatGPT e Opus lo smentiscono come soluzione duratura, ACCOLTO.
  - Il divieto resta; si possono lanciare solo subito dopo un `-Apply` con il piano a zero.
  - La guardia dentro i quattro test e il falso verde di `Test-TenantAccent.ps1:323` sono RIMANDATI alla riga LAB-TESTS-RESTORE-1A. Toccano quattro test estranei al motore, e il vincolo procedurale basta oggi.
- Oracolo: ACCOLTO.
  - `consent.aspx` puo rispondere 200 o 404.
  - Un redirect a `InternalError.htm` o `FileNotFound.htm` e un errore.
  - Prima del giro, una richiesta di riscaldamento con attesa lunga.
  - Il login si prova col POST di un test LAB esistente.

## Piano e manifest
- `Tools/Sync-KeepStoreLabSite.ps1`: piano per default, poi `-Apply`, `-Restore <cartella>`, `-SiteRoot` e `-TestSite`.
- `Tools/Test-LabSiteSync.ps1`: sito e repository finti in temp, mutanti, e la parte `-Lab`.
- Documenti:
  - registro, con la riga del task e le nuove righe LAB-DB-SYNC-1A e LAB-TESTS-RESTORE-1A;
  - Masterplan;
  - decisione;
  - riga in `docs/KEEPSTORE_LOCAL_IIS_ENVIRONMENT.md`.

## Oracolo e mutazioni
Sito finto:
- il piano trova diversi, mancanti e solo-LAB di codice;
- `-Apply` copia, mette in quarantena, non tocca `web.config` (anche nelle sottocartelle), `App_Data`, `Bin` solo-LAB e risorse grafiche;
- il manifest e coerente;
- `-Restore` riporta tutto byte per byte, cancellando i file creati;
- dopo un `-Apply` interrotto il ripristino funziona;
- si rifiuta con destinazione sbagliata, con un collegamento, con la copia di lavoro sporca e con un file cambiato dopo la sincronizzazione.

Mutanti:
- guardia tolta;
- esclusione di `web.config` tolta;
- `App_Data` incluso;
- copia di sicurezza saltata;
- ripristino che non cancella i creati;
- quarantena tolta;
- piano sempre a zero;
- controllo dell'impronta nel ripristino tolto;
- controllo dei collegamenti tolto.

LAB:
- dopo `-Apply` il piano e a zero;
- risposte attese: HOME, catalogo, scheda, carrello e login 200; `registrazione.aspx` 200 (prima errore interno); `consent.aspx` 200 o 404; `rettificaMagazzino.aspx` e `search-suggest.ashx` non piu serviti;
- CSP presente;
- `Test-CatalogQtyTouch -Lab` e un test di login LAB ancora verdi.

## Durante l'implementazione
- Guardia del LAB: il `web.config` del LAB non contiene il nome dello schema in chiaro (misurato con soli vero/falso). La guardia usa il percorso esatto, la presenza del `web.config` e l'UUID attestato del MySQL LAB in `..\mysql\data\auto.cnf`.
- Applicato il 07/12/2026 da `c89d762c`: 168 file copiati e 40 in quarantena. Copia di sicurezza: `C:\Temp\KeepStoreLabSiteBackup-20261207-202606-c89d762`. Dopo, il piano e a zero e `Test-LabSiteSync -Lab` e verde.

## Limiti
- Il LAB certifica solo il LAB.
- Le colonne del database non sono state confrontate.
- Il ripristino riporta allo stato vecchio, che e rotto.
