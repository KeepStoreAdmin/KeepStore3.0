# KEEPSTORE_RIPRESA_DA_GITHUB - ripartire dal repository su un altro PC

Task `KS-GOV-TEAM-1A` (29/11/2026). Scopo: se si perdono la chat, la memoria di Claude o il PC, il lavoro riparte **da GitHub** su un PC qualunque. Tutto cio che serve a capire e continuare il progetto sta nel repository `KeepStoreAdmin/KeepStore3.0`, ramo `frontend-rebuild`. Il repository e **pubblico** (`private: false`, misurato il 29/11/2026): non contiene e non deve contenere segreti ne dati personali.

Due livelli di ripresa, con tempi diversi:
- **Ripresa SOURCE** (minuti): clone, strumenti, revisione ChatGPT e Claude. Basta per studiare, pianificare, scrivere codice, test sintetici, PR, CI e merge.
- **Ambiente completo** (ore, con il PO): LAB MySQL, siti IIS locali, credenziali di test, immagini del cliente. Serve per le prove nel browser e sul LAB.

## 1. Cosa sta nel repository e cosa no

| Nel repository (si riprende con il clone) | Fuori dal repository (si ricrea) |
| --- | --- |
| Regole permanenti `AGENTS.md` (e `CLAUDE.md` = `@AGENTS.md`) | `web.config` con le stringhe di connessione (si parte da `web.config.example`, valori dal PO) |
| Stato dei task: `docs/KEEPSTORE_TASK_REGISTER.md` (registro unico) | Credenziali di test e depositi DPAPI (`%APPDATA%\KeepStore`, `C:\ProgramData\KeepStore`, Gestione credenziali di Windows): legati al PC, **non si copiano**, si ricreano |
| Checkpoint `docs/KEEPSTORE_START_HERE.md`, requisiti `docs/KEEPSTORE_PRODUCT_ROADMAP.md`, storico `docs/KEEPSTORE_MASTERPLAN_OPERATIVO.md` | LAB MySQL (`C:\Temp\KeepStoreRegOrderLab-20261025`): contiene dati personali, mai nel repository |
| Decisioni dei task in coda: `docs/decisioni/<task>.md` | Siti IIS locali (Smoke 8443, Integration 18443, LAB 18843) e file hosts |
| Team e flusso: `docs/KEEPSTORE_TEAM_E_FLUSSO.md`, agenti `.claude/agents/` | Immagini del cliente non versionate (`Public/assets/images/articoli`, `marche`, `settori`, loghi, pagamenti, vettori) e il template `C:\KeepStoreWeb\Templatre_Onsus` |
| Strumenti `Tools/` (test, revisione ChatGPT, manifest di pubblicazione, controllo della postazione, guardia pre-push in `Tools/hooks/`) | Memoria di Claude Code (`%USERPROFILE%\.claude\projects\C--KeepStoreWeb-KeepStore3-0\memory`): aiuto locale, non necessaria; il PO la puo copiare a mano (zip), **mai nel repository** |
| Inventari: `docs/KEEPSTORE_PAGINE_ASPX_INVENTARIO.md`, `docs/KEEPSTORE_GESTIONALE_SCHERMATE.md` | Pacchetti di revisione `.ai-review/` (locali, esclusi): la decisione utile di ogni task finisce in `docs/decisioni/` o nel Masterplan |
| Manuale Word/PDF: `docs/manuale/` | Dump del database (`Database Taikun/*.sql` locali): dati personali, solo dal PO |

## 2. Ripresa SOURCE, passo per passo

1. **Installare** (una volta): Git for Windows; GitHub CLI (`gh`); Python 3 (`py -3`); .NET Framework 4.8 (compilatore `vbc`, gia in Windows 11); Microsoft Edge; Claude Code (app desktop o riga di comando); app **Codex** di OpenAI (pacchetto `OpenAI.Codex`, con accesso ChatGPT) per la revisione ChatGPT. Facoltativo per il manuale: `py -3 -m pip install --user python-docx markdown`.
2. **Account**: `gh auth login` con l'account del progetto (permessi repo, workflow, read:org); accesso in sola lettura ai repository del gestionale `KeepStoreAdmin/KeepStoreRepo` e `KeepStoreAdmin/KeepStoreRepository2`; accesso ChatGPT nell'app Codex; accesso a Claude.
3. **Clone nel percorso canonico** (regole, test e memoria lo presuppongono):
   `git clone https://github.com/KeepStoreAdmin/KeepStore3.0 C:\KeepStoreWeb\KeepStore3.0` poi `git -C C:\KeepStoreWeb\KeepStore3.0 checkout frontend-rebuild`.
4. **Configurazione locale di Git** (non viaggia col clone): `powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Install-KeepStoreGitSetup.ps1` (guardia pre-push: niente push su `main`, niente force o cancellazione di `frontend-rebuild`; esclusione di `.ai-review/` e `.claude/worktrees/`).
5. **Controllo della postazione**: `powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Get-KeepStoreWorkstationStatus.ps1` (sola lettura: dice cosa manca, non stampa segreti).
6. **Revisione ChatGPT**: una prova senza contenuto di progetto: creare una cartella vuota con un `proposta.md` di una riga («rispondi OK») e lanciare `Tools\Invoke-KeepStoreCodexReview.ps1 -Folder <cartella> -Effort high`; deve rispondere con `CODEX_REVIEW_OK model=gpt-6.3-astra` (modello GPT-6.3 Astra, decisione PO 18/12/2026).
7. **Avviare Claude Code dalla cartella del progetto** e scrivere `KS-RIPRENDI` (contratto in `AGENTS.md`): legge AGENTS, START_HERE, il registro e la roadmap, confronta con GitHub e propone il prossimo task. Il **modello** dell'esecutore lo sceglie il PO dal menu del modello (una sessione non puo cambiarlo da sola): Opus per i task L (ordini, prezzi, autenticazione, segreti, database), Sonnet per S e M.
8. **Prima verifica tecnica**: `git status` (staging vuoto), un test piccolo (es. `Tools\Test-KeepStoreReleaseManifest.ps1`), `Tools\Run-KeepStoreRelatedTests.ps1 -ListOnly`.

Attenzione: un clone NUOVO ripristina anche i file che sulla copia attuale risultano cancellati in locale (oggi 4: due log in `App_Data/Logs`, `Database Taikun/KeepStore.sql`, `Public/assets/keepstore/README.md`). Non vanno ricancellati alla cieca: lasciarli e chiedere al PO.

## 3. Ambiente completo (con il PO)

1. **web.config**: copiare `web.config.example` in `web.config` e compilare i valori (solo il PO, mai in chat ne in un file versionato).
2. **Credenziali di test**: il PO le ricrea sul PC nuovo con un prompt mascherato (DPAPI non si trasferisce fra PC o utenti): accesso al LAB (`%APPDATA%\KeepStore\lab-13317-claude.clixml` per l'account `ks_claude_lab`), utenti dei siti Smoke e LAB, credenziale e-mail con `Tools\Set-EmailTransportCredential.ps1 -ApplicationPoolName <pool>`. Elenco e regole: `docs/KEEPSTORE_SECRET_PROTECTION_STANDARD.md`.
3. **LAB MySQL**: MySQL 8.4.13 (dal 13/12/2026, stessa versione della produzione; pacchetto `mysql-8.4.13.1-winx64.zip`, procedura in `docs/KEEPSTORE_MYSQL_8_4_UPGRADE_PLAN.md`) in archivio zip, cartelle `engine`, `data`, `private`, file `private\mysqld-lab.ini` (porta 13317, solo 127.0.0.1, TLS), dump di `taikun` fornito dal PO, migrazioni del repository, account `ks_claude_lab` con il ciclo amministrativo (testo in `AGENTS.md` e `docs/KEEPSTORE_LAB_DB_OPERATING_RECORD.md`). Il dump contiene dati personali: resta solo sul PC.
4. **Siti IIS locali**: pool e siti Smoke 8443, Integration 18443, LAB 18843 con `appcmd` da amministratore; il file hosts deve puntare i nomi a `127.0.0.1` (sul PC attuale puntano al server online). Dettagli in `docs/KEEPSTORE_LOCAL_IIS_ENVIRONMENT.md`.
5. **Immagini e template**: copiare dal PC vecchio o da un backup del PO le immagini non versionate e `C:\KeepStoreWeb\Templatre_Onsus`.
6. **Memoria di Claude** (facoltativa): il PO puo copiare la cartella `memory` nello stesso percorso sotto `%USERPROFILE%\.claude\projects\C--KeepStoreWeb-KeepStore3-0\`. Senza memoria si lavora lo stesso: le regole e lo stato sono nei documenti.

## 4. Regole durante e dopo il passaggio

- **Un solo esecutore**: non lavorare in parallelo sullo stesso ramo da due PC. Prima di spegnere il vecchio PC: nessun task a meta (o checkpoint scritto), nessun commit non spinto (`git status`, `git log origin/frontend-rebuild..`).
- **Lavoro non spinto**: tutto cio che non e su GitHub non esiste per il PC nuovo. Per questo ogni task chiude con commit, PR, merge FF e una riga nel registro.
- **Pubblicazione**: si pubblica solo lo SHA revisionato scritto nel registro, verificato con `Tools\Get-KeepStoreReleaseManifest.ps1` (vedi `docs/KEEPSTORE_TEAM_E_FLUSSO.md`).
