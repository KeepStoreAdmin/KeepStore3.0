# KEEPSTORE_TEAM_E_FLUSSO - il team, il flusso di lavoro e come ricrearli

Task `KS-GOV-TEAM-1A` (29/11/2026), richiesta del PO di rivedere il team, ottimizzare i token e rendere il lavoro ripartibile da GitHub. Le regole vincolanti restano in `AGENTS.md` (Flusso di lavoro canonico, decisione PO 2026-11-19 e 2026-11-24): questo documento le **applica** e dice come ricostruire il team su un PC nuovo. In caso di conflitto prevale `AGENTS.md`.

## 1. Il team

| Ruolo | Chi | Modello e potenza | Cosa fa | Come si ricrea |
| --- | --- | --- | --- | --- |
| PO | Germano | - | priorita, decisioni commerciali, un si per task, pubblicazione sul server | - |
| CODE (esecutore) | Claude Code nella copia canonica | **Fable 5.2** per i task L (ordini, prezzi, carrello, checkout, autenticazione, segreti, database, salvataggi, contabilita e rilasci del gestionale; decisione PO 17/12/2026; **Opus 5.6 ammesso**, decisione PO 28/12/2026); **Opus 5.5** high per M; **Sonnet 5.5** per S. Lo sceglie il PO dal menu del modello: una sessione non puo cambiare da sola il proprio modello | verifica, pacchetto, decisione, unico che scrive codice, test, PR, CI, merge FF, sincronizzazione, documenti | app Claude Code aperta su `C:\KeepStoreWeb\KeepStore3.0` |
| Analista (primo parere) | ChatGPT tramite l'app Codex | **GPT-6.3 Astra** (decisione PO 18/12/2026), effort scelto da CODE: high per S, xhigh per M e L, max solo L sistemico col motivo; se Astra non e disponibile lo script ripiega da solo su **GPT-6.2 Sol**; un solo giro per task | impatto su database, pagine, gestionale, aziende, sicurezza; verdetti e difetti | `Tools/Invoke-KeepStoreCodexReview.ps1` (login ChatGPT nell'app Codex) |
| Revisore (secondo parere) | sottoagente Claude | **Opus 5.5**, effort scelto da CODE (high per S e M, xhigh per L), sola lettura imposta dagli strumenti | lavora sul pacchetto E sulla risposta di ChatGPT, verifica sul codice reale | `.claude/agents/keepstore-revisore.md` (versionato) |
| Esploratori | sottoagenti Claude | **Sonnet** (o Haiku per elenchi semplici) | inventari e misure in parallelo, scrivono un file e rispondono con 8-10 righe | `.claude/agents/keepstore-esploratore.md` |
| Revisione del diff (task L) | skill `/code-review` e `/security-review` di Claude Code | livello high (mai max/ultra senza richiesta del PO) | rilegge il diff finale prima del merge | integrate in Claude Code |
| Terza lettura (eccezione) | Fable 5.2 | solo con il si del PO per quel task, quando l'esecutore non e gia Fable | dubbio architetturale non risolvibile con una misura | sottoagente con `model: fable` |
| Collaudatore del gestionale | sottoagente Claude | **Opus**, effort high (scrive banchi che scrivono e ripristinano righe del LAB) | per una maschera scrive e lancia il banco sul solo LAB, con istantanea e ripristino identico; base e candidato, mutazioni, tempi; non scrive codice del prodotto | `.claude/agents/keepstore-collaudatore-gestionale.md` |
| Analista UX e funzioni del gestionale | sottoagente Claude | **Sonnet**, effort high, sola lettura | inventario delle funzioni reali, difetti d'uso con prove, restyling secondo la sezione 7, miglioramenti e funzioni nuove (proposte) | `.claude/agents/keepstore-analista-gestionale.md` |
| Gestionale | Enzo | - | maschere, schema e programma di allineamento dei database; merge delle PR di KeepStoreRepo finche la [proposta di rilascio](KEEPSTORE_GESTIONALE_RILASCIO.md) non e in vigore | consegne in `docs/` |

## 2. Il flusso (sei passaggi di AGENTS.md, con i controlli aggiunti il 29/11/2026)

0. **Registro**: leggere `docs/KEEPSTORE_TASK_REGISTER.md` (stato) e la Roadmap (requisito); se il task e gia SOURCE o superato, non si rifa.
1. **Verifica**: richiesta del PO con le sue parole, Git e manuali, fatto misurato. In piu, sempre:
   - **pagine ASPX esistenti**: confrontare con `docs/KEEPSTORE_PAGINE_ASPX_INVENTARIO.md` e il codice: modificare la pagina esistente oppure crearne una nuova e ritirare la vecchia con un ponte (301/410) in un task proprio, con il si del PO e prove su POST, postback, callback esterni e caricamento dinamico;
   - **gestionale**: se il task tocca tabelle o regole condivise, guardare le maschere in `KeepStoreRepo` e `KeepStoreRepository2` (sola lettura, inventario in `docs/KEEPSTORE_GESTIONALE_SCHERMATE.md`); in caso di dubbio **una domanda al PO**.
2. **Pacchetto** in `.ai-review/<task>/` (locale): problema e audit, ipotesi da smontare, al massimo 6 domande.
3. **ChatGPT GPT-6.3 Astra** (effort per livello, in background); CODE intanto prepara solo test e fixture.
4. **Revisore Opus 5.5** sul pacchetto e sulla risposta di ChatGPT.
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
- Inventari e misure ampie: sottoagenti Sonnet/Haiku in parallelo; Opus solo per revisione ed esecuzione L; ChatGPT (GPT-6.3 Astra) un solo giro per task; nessuna revisione ripetuta su materiale invariato.
- Dal 28/12/2026 (decisione PO): **lavori in parallelo** con un responsabile per file, copie separate e una sola unione alla volta; **osservazione respinta** su database, soldi o accessi: il revisore risponde, e se resta il disaccordo decide GERMANO. Testo unico in [AGENTS.md](../AGENTS.md), Flusso di lavoro canonico.
- File grandi letti solo a pezzi (Grep mirato, offset/limit); il Masterplan non si rilegge (si usa il registro).
- I pacchetti per ChatGPT contengono solo estratti pertinenti (niente file JSON grandi nella cartella: rallentano fino al timeout).
- Indice della memoria di Claude sotto 24 KB (oltre, le ultime righe non si caricano).
- Prossimo risparmio (task dedicato `KS-GOV-AGENTS-SLIM-1A`, NON AVVIATO): `AGENTS.md` (circa 96 KB, caricato a ogni turno) ridotto spostando le parti storiche negli allegati normativi con una mappa clausola per clausola, senza perdere regole vigenti.

## 5. Il team del gestionale (task `KS-GOV-TEAM-GESTIONALE-1A`, 17/12/2026)

Missione del PO (17/12/2026): rendere il gestionale avanzato come il sito; per ogni schermata insieme restyling, prova di tutte le funzioni sul LAB, correzione e miglioramento del codice, proposte di funzioni nuove ([procedura](KEEPSTORE_GESTIONALE_RILASCIO.md#1-che-cosa-fa-ogni-schermata-oltre-al-restyling)). Il filone ha una sessione dedicata di Claude Code. Valgono il Flusso di lavoro canonico di `AGENTS.md` e il [metodo della sezione 6](KEEPSTORE_GESTIONALE_SCHERMATE.md#6-metodo-per-modificare-le-maschere-del-gestionale-decisione-po-14122026); qui solo chi fa che cosa per una maschera.

| Passo | Chi | Che cosa produce |
| --- | --- | --- |
| 0. Si del PO per la maschera | PO | nome della maschera (o del gruppo nominato); senza il si il codice non si tocca |
| 1. Verifica | CODE, con l'**esploratore** (chiamanti, tabelle, menu) e l'**analista** (`analisi-ux.md`) in parallelo | fatti con file:riga, funzioni di oggi, proposte |
| 2. Pacchetto | CODE | `proposta.md`: problema, audit, piano del restyling, funzioni da provare, proposte gia approvate dal PO |
| 3. Primo parere | ChatGPT **GPT-6.3 Astra**, effort scelto da CODE per livello | impatto su maschera, classe comune, database condiviso col sito, aziende |
| 4. Secondo parere | **revisore** Opus 5.5, sola lettura | verdetti con prove, cio che manca |
| 5-6. Decisione e codice | CODE (unico che scrive il codice, nel worktree del task) | `decisione.md`, poi codice in un ramo `task/<NOME>` di KeepStoreRepo |
| Prova | **collaudatore** Opus | banco sul LAB, base rossa e candidato verde, mutazioni, tempi, `collaudo.md`; schermate per il PO |
| PR e merge | CODE apre la PR; merge di Enzo | finche la proposta di rilascio non e in vigore |

Livello: L se la maschera scrive tabelle condivise col sito, prezzi, documenti, giacenze, pagamenti o la classe comune (`MSqlConnection`); altrimenti M (S solo per una correzione di una riga). Le funzioni nuove restano proposte finche il PO non dice si. Divieti fissi per tutti: mai il database vero (in Debug il login prende la connessione dall'archivio centrale), mai le righe 54-55 di `MSqlConnection.vb`, `Installazione/upload.bat` e `upload2.bat` (mai eseguire `Rilascio.bat` o `Rilascio.ps1`, che decifra la connessione al database centrale: li lancia solo il PO) e il codice di licenza di Janus; `frmDocumento2.vb` in cp1252 con CRLF, gli altri `.vb` in UTF-8 con BOM, mai `sed -i`.

Limite noto: la ricetta di compilazione e i banchi (`C:\Temp\KeepStoreCanaliSocialBuild`, strumenti in `C:\Temp\KeepStoreQ34FixBuild-*`) vivono solo su questo PC e non nel repository; su un PC nuovo vanno ricreati. Portarli in un repository (senza licenza di Janus ne segreti) e una proposta, non avviata.

## 6. Ricreare il team su un PC nuovo

1. Procedura `docs/KEEPSTORE_RIPRESA_DA_GITHUB.md` (clone, strumenti, guardia Git, controllo della postazione).
2. Gli agenti in `.claude/agents/` arrivano col clone: Claude Code li trova da solo aprendo la cartella del progetto.
3. ChatGPT: app Codex con login; prova con un pacchetto di una riga.
4. Modello dell'esecutore: il PO lo sceglie dal menu all'inizio della sessione (Opus per i task L).
5. Primo messaggio: `KS-RIPRENDI`.
