# Decisione REPO-CLEANUP-THUMBS-DB-1A (S, ChatGPT xhigh, revisore Opus S, esecutore Opus 5.5)

Misure di CODE: 32 `Thumbs.db` versionati (20 in `Images/`, 11 in `Public/`, 1 in `ico/`; la riga 8 della proposta era sbagliata); un solo `.gitignore` nel repository, riga 9 `Thumbs.db`; in un repository di prova con `core.ignorecase=false` `Thumbs.db` non esclude `thumbs.db`, mentre `[Tt][Hh][Uu][Mm][Bb][Ss].[Dd][Bb]` esclude `Thumbs.db`, `Images/sub/thumbs.DB` e non `thumbsXdb`; `check-ignore --no-index -v` stampa `.gitignore:<riga>:<regola>` e per una negazione `!...` esce comunque 0.

| Punto | Esito | Prova / motivo |
|---|---|---|
| Regola portabile `[Tt][Hh][Uu][Mm][Bb][Ss].[Dd][Bb]` al posto di `Thumbs.db` | ACCOLTO (CONSIGLIATO, non BLOCCANTE) | ChatGPT + Opus; la CI e Windows (ignorecase=true), il buco c'e sui clone Linux/macOS; misura sopra |
| Oracolo di comportamento: `git -c core.ignorecase=false -c core.excludesFile= check-ignore --no-index -v` su sonde (i 32 percorsi, `Thumbs.db`, `Images/sub/thumbs.DB`, `Public/Banner/THUMBS.DB`): fonte `.gitignore`, regola senza `!` | ACCOLTO | Opus: senza fonte e senza `!` un `excludesFile` globale o una negazione darebbero un falso verde; il controllo testuale con `Trim()` sparisce |
| Righe D: il server deve applicare le 32 cancellazioni (il manifest di rilascio da FAIL su una riga D ancora presente) | ACCOLTO, frase «indifferente» tolta | `Get-KeepStoreReleaseManifest.ps1:183-184`; CONSEGNA SERVER sospesa |
| Staging uguale alle 32 righe esatte prima del commit | ACCOLTO | confronto `git diff --cached --name-status` con `01-thumbs-tracciati.txt` (una volta, nel procedimento) |
| Collegamento al gate CI (`Invoke-CiGate 'THUMBS_DB' ... -SkipMutants`) | ACCOLTO | `Invoke-KeepStoreCiGates.ps1:70-72` chiama solo segreti, carrello, precompilazione: senza chiamante la regola si perde |
| `listini.aspx.vb` e `Thumbs.db` | SMENTITO come rischio | `:840` `username` = `UtentiID` numerico; `Logo_Listini` resta con 17 file |
| Cartelle `Public/Banner`, `Public/ebay` vuote dopo la pulizia | NESSUNA AZIONE | nessun riferimento nel codice; niente segnaposto |
| `findUserLogo` confronta per sottostringa (`:1749`): logo di un altro cliente mostrato e cancellabile (`:1731`) | RIMANDATO, task separato | preesistente, fuori perimetro; listini.aspx gia in attesa del PO |
| 17 loghi clienti (nome = ID cliente) in `Public/Logo_Listini/` nel repository pubblico | RIMANDATO, decisione PO | riservatezza commerciale, non dati personali diretti |

Piano: `.gitignore` riga 9 -> regola portabile; `git rm --cached` dei 32 percorsi (i file restano sul disco); `Tools/Test-RepoNoThumbsDb.ps1` riscritto (T1 indice senza Thumbs.db, T2 sonde ignorate da `.gitignore` senza negazione); riga THUMBS_DB in `Invoke-KeepStoreCiGates.ps1`.
Oracolo: test rosso prima (T1 32 percorsi, T2 sonde in maiuscolo non ignorate). Mutanti (repository di prova con `.gitignore` alterato o indice in memoria): MT1 Thumbs.db rimesso nell'indice; MT2 regola tolta; MT3 regola semplice `Thumbs.db` (sonde in maiuscolo); MT4 `!Images/Thumbs.db` aggiunto.
Criterio: test verde, 4 mutanti scoperti, gate CI verde sullo SHA, staging = 32 righe D + 3 file. Limiti: sul server Windows i Thumbs.db possono ricrearsi aprendo le cartelle; la loro cancellazione sul server segue la consegna (sospesa). Gate di certezza: PASS.
