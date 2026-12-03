# Decisione GUARD-QUOTED-PATHS-1A (M, ChatGPT xhigh, revisore Opus completo, esecutore Opus 5.5)

Misure di CODE (repository di prova fuori dal progetto, git 2.52 locale; CI `windows` con git 2.56.1 dal log del run 47085081206):
difetto A (nomi tra virgolette saltati) e B (`++ note` spegne il resto) riprodotti; `diff.interHunkContext=10` mette righe di contesto anche con `--unified=0`, `--inter-hunk-context=0` le toglie;
`--src-prefix=a/ --dst-prefix=b/` prevale su `diff.noprefix`, `diff.mnemonicPrefix`, `diff.srcPrefix/dstPrefix`; `-diff` in `.gitattributes` da solo `Binary files ... differ`;
binari gia nel repository: jpg png gif webp db dll otf ttf swf psd ico refresh pdf zip woff rar msi mp3 exe eot docx.

| Punto | Esito | Prova / motivo |
|---|---|---|
| Lettore del diff a stati con conteggi di `@@` (righe `+ - spazio` scalate, `\` ignorata), intestazioni solo prima del primo `@@`, conteggi esauriti a ogni `diff --git` e a EOF, percorso azzerato a ogni file, riga inattesa = `SECRETS_GUARD_GIT_FAILED` | ACCOLTO (BLOCCANTE) | ChatGPT + Opus; difetto B riprodotto |
| Formato fissato: `-c core.quotePath=true`, `--src-prefix=a/ --dst-prefix=b/`, `--inter-hunk-context=0`, `--no-textconv`, `--no-relative`, `--no-renames` | ACCOLTO (BLOCCANTE) | misure sopra; `--src/dst-prefix` al posto di `--default-prefix` (Opus: funziona anche con git vecchi); `--no-renames` rende un rinomina = aggiunta intera (piu righe controllate, numstat semplice) |
| Nome: stringa C di git (`\a\b\t\n\v\f\r\"\\`, ottali come byte) -> UTF-8 stretto; un TAB finale tolto anche dopo la virgoletta; deve iniziare con `b/`; `/dev/null` = nessuna riga aggiunta ammessa | ACCOLTO | Opus (c1, c2) |
| Controllo incrociato con `--numstat -z` (stesse opzioni): stessi file con righe aggiunte e stesso numero di righe, altrimenti fail chiuso | ACCOLTO | Opus c5: scopre ogni deriva futura del formato senza dimostrare la tabella degli escape |
| Binari (`-` `-` in numstat): rifiuto `BINARY_CONTENT_UNCHECKED` se l'estensione non e fra i tipi binari noti (immagini, font, office, archivi, audio/video, dll/exe/msi/pdb, refresh; non `db`: un database non va pubblicato) | ACCOLTO (nello stesso task) | Opus: e un modo di saltare righe aggiunte, cioe lo stesso meccanismo; elenco dalle estensioni reali del repository, i PNG dei bollini restano ammessi |
| Oracolo: riga esatta `SECRETS_GUARD_REJECT <codice> <nome decodificato>` e `changed_files=N` nei PASS | ACCOLTO (BLOCCANTE) | ChatGPT + Opus |
| Fatto 5 (hook pre-push chiama la guardia) | SMENTITO, corretto | `Tools/hooks/pre-push` controlla solo i riferimenti; chiamante reale `Tools/Invoke-KeepStoreCiGates.ps1:70` |
| Staged diverso dalla working copy (uso locale) | RIMANDATO | fuori scope; la CI parte da checkout pulito |
| Test che leggono il testo della guardia (Test-Order*: percorsi approvati e prefissi dell'autoprova) | VINCOLO | testo citato lasciato identico; i 4 test fra i correlati |

Casi nuovi nell'autoprova (entrypoint Git reale): rifiuto esatto per `caffè.txt`, `a b.txt`, `caffè x.txt`, `++ note` + password, `++ b/fake.ps1` + una password senza virgolette che inizia con `$` in `.txt`, password dopo `\ No newline`, config della fixture con `diff.noprefix`, `diff.mnemonicPrefix`, `diff.interHunkContext`, `.gitattributes` `-diff` su `.txt`; PASS esatti: `.ps1` non ASCII con valore fixture (`changed_files=1`), riga rimossa `-- x` e righe aggiunte vuote, PNG aggiunto (binario ammesso).
Mutanti (5): virgolette -> percorso nullo; intestazione accettata dentro un blocco; TAB finale non tolto; ottali non decodificati; regola dei binari tolta. Il controllo incrociato numstat non ha un mutante: con il lettore corretto non scatta mai (rete di sicurezza contro derive future del formato, dichiarata).
Criterio: autoprova e `-GitCandidateSelfTest` verdi, mutanti uccisi, guardia PASS sul diff reale della stable da 60 commit prima, test correlati verdi. Gate di certezza: PASS (limite: git piu vecchi di 2.x non provati; `core.attributesFile` locale resta coperto dal rifiuto dei binari).

Esecuzione: primo giro tutto `GIT_FAILED` (con `--unified=0` git stampa anche la patch dopo il numstat): opzioni del numstat separate, senza `--unified`.
