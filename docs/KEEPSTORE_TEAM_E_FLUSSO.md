# KEEPSTORE_TEAM_E_FLUSSO - il team, il flusso di lavoro e come ricrearli

Task `KS-GOV-TEAM-1A` (29/11/2026), richiesta del PO di rivedere il team, ottimizzare i token e rendere il lavoro ripartibile da GitHub. Le regole vincolanti restano in `AGENTS.md` (Flusso di lavoro canonico, decisione PO 2026-11-19 e 2026-11-24): questo documento le **applica** e dice come ricostruire il team su un PC nuovo. In caso di conflitto prevale `AGENTS.md`.

## 1. Il team

| Ruolo | Chi | Modello e potenza | Cosa fa | Come si ricrea |
| --- | --- | --- | --- | --- |
| PO | Germano | - | priorita, decisioni commerciali, un si per task, pubblicazione sul server | - |
| CODE (esecutore) | Claude Code nella copia canonica | **Opus 5.5** per i task L (ordini, prezzi, carrello, checkout, autenticazione, segreti, database); **Sonnet 5.5** per S e M. Lo sceglie il PO dal menu del modello: una sessione non puo cambiare da sola il proprio modello | verifica, pacchetto, decisione, unico che scrive codice, test, PR, CI, merge FF, sincronizzazione, documenti | app Claude Code aperta su `C:\KeepStoreWeb\KeepStore3.0` |
| Analista (primo parere) | ChatGPT tramite l'app Codex | effort **xhigh**, sempre, un solo giro per task | impatto su database, pagine, gestionale, aziende, sicurezza; verdetti e difetti | `Tools/Invoke-KeepStoreCodexReview.ps1` (login ChatGPT nell'app Codex) |
| Revisore (secondo parere) | sottoagente Claude | **Opus**, sola lettura imposta dagli strumenti | lavora sul pacchetto E sulla risposta di ChatGPT, verifica sul codice reale | `.claude/agents/keepstore-revisore.md` (versionato) |
| Esploratori | sottoagenti Claude | **Sonnet** (o Haiku per elenchi semplici) | inventari e misure in parallelo, scrivono un file e rispondono con 8-10 righe | `.claude/agents/keepstore-esploratore.md` |
| Revisione del diff (task L) | skill `/code-review` e `/security-review` di Claude Code | livello high (mai max/ultra senza richiesta del PO) | rilegge il diff finale prima del merge | integrate in Claude Code |
| Terza lettura (eccezione) | Fable 5.2 | solo con il si del PO per quel task | dubbio architetturale non risolvibile con una misura | sottoagente con `model: fable` |
| Gestionale | Enzo | - | maschere, schema e programma di allineamento dei database | consegne in `docs/` |

## 2. Il flusso (sei passaggi di AGENTS.md, con i controlli aggiunti il 29/11/2026)

0. **Registro**: leggere `docs/KEEPSTORE_TASK_REGISTER.md` (stato) e la Roadmap (requisito); se il task e gia SOURCE o superato, non si rifa.
1. **Verifica**: richiesta del PO con le sue parole, Git e manuali, fatto misurato. In piu, sempre:
   - **pagine ASPX esistenti**: confrontare con `docs/KEEPSTORE_PAGINE_ASPX_INVENTARIO.md` e il codice: modificare la pagina esistente oppure crearne una nuova e ritirare la vecchia con un ponte (301/410) in un task proprio, con il si del PO e prove su POST, postback, callback esterni e caricamento dinamico;
   - **gestionale**: se il task tocca tabelle o regole condivise, guardare le maschere in `KeepStoreRepo` e `KeepStoreRepository2` (sola lettura, inventario in `docs/KEEPSTORE_GESTIONALE_SCHERMATE.md`); in caso di dubbio **una domanda al PO**.
2. **Pacchetto** in `.ai-review/<task>/` (locale): problema e audit, ipotesi da smontare, al massimo 6 domande.
3. **ChatGPT xhigh** (in background); CODE intanto prepara solo test e fixture.
4. **Revisore Opus** sul pacchetto e sulla risposta di ChatGPT.
5. **CODE verifica ogni punto** sul codice.
6. **Decisione** (`decisione.md`, al massimo 40 righe), poi test rosso, codice, mutanti, self-review, test correlati. In piu:
   - **copia separata**: prima del push i test correlati e la precompilazione girano anche su un worktree pulito dello SHA candidato; il candidato non cambia fra la prova, la CI e il push (stesso SHA);
   - **registro**: una riga per il task nello stesso commit dei documenti;
   - **decisione nel repository** se il task resta in coda o e spezzato: `docs/decisioni/<task>.md`;
   - CI verde sullo SHA esatto, preflight, merge FF-only, sincronizzazione A-I.

Esenti dalla catena (come prima): lavori solo documentali, operazioni Git, risposte, ricognizioni. Gli **script** sono codice: passano dalla catena.

## 3. Pubblicazione legata al commit revisionato (CONSEGNA SERVER SOSPESA finche il PO non la riapre)

1. Nel registro: lo SHA revisionato del task (merge FF in `frontend-rebuild`) e l'ultimo SHA pubblicato per quell'ambiente (baseline).
2. Manifest: `powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Get-KeepStoreReleaseManifest.ps1 -Sha <revisionato> -Base <baseline> -OutFile rilascio.csv` (copia separata: worktree temporaneo; file aggiunti, modificati, rinominati ed eliminati con lo SHA-256 dei byte esatti; uno SHA non integrato e rifiutato).
3. **Prima** di copiare: verificare la destinazione contro il manifest della baseline (`-Sha <baseline> -Base <sha precedente> -VerifyFolder <server>`): se fallisce il server non e quello atteso, fermarsi.
4. Copiare i file del manifest (prima i file nuovi di `App_Code`), togliere i file con stato D e i vecchi nomi dei rinominati.
5. **Dopo** la copia: `-Sha <revisionato> -Manifest rilascio.csv -VerifyFolder <server>` deve dire `RELEASE_VERIFY PASS`.
6. Rollback: ricopiare dal manifest della baseline. Database (migrazioni, routine), `web.config` e configurazioni protette **non** sono nel manifest: si trattano a parte, con le istruzioni della voce del Masterplan.
7. Aggiornare il registro: PUBBLICATO <ambiente, data, SHA, esito della verifica>.

## 4. Consumo dei token (regole pratiche)

- La chat resta breve: il lavoro sta nei file (pacchetti, decisioni, inventari, registro); i sottoagenti scrivono un file e rispondono con poche righe.
- Inventari e misure ampie: sottoagenti Sonnet/Haiku in parallelo; Opus solo per revisione ed esecuzione L; ChatGPT xhigh un solo giro per task; nessuna revisione ripetuta su materiale invariato.
- File grandi letti solo a pezzi (Grep mirato, offset/limit); il Masterplan non si rilegge (si usa il registro).
- I pacchetti per ChatGPT contengono solo estratti pertinenti (niente file JSON grandi nella cartella: rallentano fino al timeout).
- Indice della memoria di Claude sotto 24 KB (oltre, le ultime righe non si caricano).
- Prossimo risparmio (task dedicato `KS-GOV-AGENTS-SLIM-1A`, NON AVVIATO): `AGENTS.md` (circa 96 KB, caricato a ogni turno) ridotto spostando le parti storiche negli allegati normativi con una mappa clausola per clausola, senza perdere regole vigenti.

## 5. Ricreare il team su un PC nuovo

1. Procedura `docs/KEEPSTORE_RIPRESA_DA_GITHUB.md` (clone, strumenti, guardia Git, controllo della postazione).
2. Gli agenti in `.claude/agents/` arrivano col clone: Claude Code li trova da solo aprendo la cartella del progetto.
3. ChatGPT: app Codex con login; prova con un pacchetto di una riga.
4. Modello dell'esecutore: il PO lo sceglie dal menu all'inizio della sessione (Opus per i task L).
5. Primo messaggio: `KS-RIPRENDI`.
