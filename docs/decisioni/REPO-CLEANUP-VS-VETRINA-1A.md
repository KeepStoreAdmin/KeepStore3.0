# Decisione REPO-CLEANUP-VS-VETRINA-1A (S, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Misure di CODE: nessun file del sito usa i percorsi vecchi (solo due test, uno li vieta, l'altro copia da `Public\Bollini`); gestionale `frmBollini` non carica immagini; `bollini_vetrina.path` sul LAB = `novita.png`, `offertaSpeciale.gif`, `sottocosto.jpg` (tutti fra i 4 file); 40 file tracciati (.vs 6, Images/vetrina_interna 16, Images/cifre_vetrina 13, Public/Bollini 5); i 4 bollini sono identici nelle due cartelle.

| Punto | Esito | Prova |
|---|---|---|
| 4 bollini standard spostati (`git mv`) in `Public/assets/images/bollini/` (anche `superOfferta.png`, che c'e in `Public/Bollini`) | ACCOLTO | ChatGPT fatto 4, Opus |
| `git rm` di `Images/vetrina_interna/`, `Images/cifre_vetrina/` e del resto di `Public/Bollini/` | ACCOLTO | non usati dopo PR 733; le cifre fanno parte dei vecchi file della vetrina (richiesta del PO «usa i nuovi percorsi»), motivazione scritta |
| `.vs/` tolto con `git rm --cached` (la cache locale resta sul PC) | ACCOLTO | Opus |
| `.gitignore`: `.vs/` e `Thumbs.db` | ACCOLTO | nessun Thumbs.db non tracciato nell'inventario (Opus): conteggi invariati |
| `.vscode/` in `.gitignore` | SCARTATO | cambierebbe i non tracciati dell'inventario 53/52/4 |
| Altri ~30 `Thumbs.db` tracciati fuori perimetro | RIMANDATO | task di pulizia separato |
| Controllo sorgente dall'indice Git: 4 nomi esatti nel percorso nuovo, immagini valide (firma PNG/GIF/JPEG), zero file sotto le cartelle vecchie e `.vs/` | ACCOLTO (BLOCCANTE ChatGPT) | percorsi ancorati alla radice, non il disco (worktree in `.claude/`) |
| Test nel browser: bollino copiato sempre dal percorso nuovo, `complete && naturalWidth > 0` | ACCOLTO | ChatGPT F |
| Storia di Git | LIMITE | file tolti dalla revisione corrente, non dalla storia (riscriverla e vietato) |
| Server: prima pagina nuova e bollini nel percorso nuovo, poi le cancellazioni (manifest con `-Base`) | DETTO AL PO | consegna sospesa |

Mutazioni del controllo: un bollino mancante, un file vecchio rimesso, `.vs` rimesso. Gate di certezza: PASS.

## Aggiunta 03/12: la guardia dei segreti si blocca (pacchetto `aggiunta-guardia.md`, solo revisore Opus sulla parte cambiata: SICURO)
Misura di CODE: `git diff` figlio fermo (0,11 s di CPU) per ore; unico file del diff non UTF-8 = `jquery.ferro.ferroSlider-1.1.1.js` (Latin-1, cancellato dal task); `Invoke-GuardGit` decodifica in UTF-8 stretto dentro `ReadToEndAsync` (riga 30/41): errore -> tubo non svuotato -> `WaitForExit()` senza limite (riga 43).

| Punto | Esito | Prova |
|---|---|---|
| A: leggere sempre i byte (stdout e stderr) fino alla fine, poi decodificare; errore di decodifica -> `SECRETS_GUARD_GIT_FAILED` | ACCOLTO | Opus: con l'eccezione originale la riga 443 darebbe `SECRETS_GUARD_FAILED` |
| Tempo massimo di git (10 minuti) poi `Kill` e `SECRETS_GUARD_GIT_FAILED` | ACCOLTO (Opus CONSIGLIATO) | ogni altro stallo oggi blocca in silenzio |
| Diff del contenuto: UTF-8 stretto solo sulle righe `+`, le altre (righe tolte, intestazioni `@@` con testo vecchio) senza perdite | ACCOLTO (Opus CONSIGLIATO) | un file Latin-1 modificato con righe aggiunte ASCII non deve bloccare |
| B: `--diff-filter=d` nella scansione del contenuto | ACCOLTO | Opus: rinomine = R (lette), `-C`/`-B` non attivi: nessuna riga aggiunta nascosta; in piu il testo dei file cancellati solo in locale (dump compreso) non passa piu nel tubo |
| C: autoprova con 3 casi oltre 64 KB (cancellato Latin-1 -> PASS; modificato Latin-1 + riga ASCII -> PASS; riga aggiunta non UTF-8 -> GIT_FAILED), vista bloccata/rossa prima | ACCOLTO | Opus: un fixture piccolo non riproduce il blocco |
| Nomi di file non ASCII tra virgolette (`+++ "b/...`) mai controllati | RIMANDATO | difetto preesistente, task separato GUARD-QUOTED-PATHS-1A in coda |
