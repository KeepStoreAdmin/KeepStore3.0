# Decisione LAB-WRITERS-LOCK-1A — vetrina e feed scrivono sul LAB solo con lucchetto, LAB allineato e ripristino di cio che possiedono (L)

livello L (alzato da S: il feed crea offerte di prova; ChatGPT e Opus concordi) | ChatGPT xhigh eseguita | revisore Opus eseguito | esecutore Opus 5.5 high

## Fatti verificati da CODE
- `articoli.NoPromo` e `int`, ammette NULL, predefinito 0. Sul LAB: nessun NULL, 10 righe a 1, 11992 a 0 (misura `information_schema` + GROUP BY).
- Migrazione del feed assente sul LAB: `export_opzioni` non esiste (misura). C3 resta utile per il futuro.
- Offerte create in ordine 9990101 e seguenti. `prezzo-promo-maggiore` prende la 9990114, `articolo-NoPromo` la 9990115. Quindi `-Cleanup` (`:381`) rimette l'articolo sbagliato: CONFERMATO.
- I bollini sono tracciati (`git ls-files`): li confronta la guardia, e il LAB sincronizzato li ha uguali.

## Punti
- **B1** (ordine nel feed): ACCOLTO. Mutex, poi guardia (`Enter-LabSiteTest -OwnFiles $siteFiles`), poi UUID, poi la fotografia `$orig`. `$siteFiles` resta definita prima.
- **B2** (`finally` distruttivo): ACCOLTO. Tutti i rifiuti stanno prima di `try {`: cartella gia presente, id occupati, migrazione gia applicata, tabelle `ks_feedengine_*` gia presenti. Cosi il `finally` tocca solo cio che il test ha creato.
- **B3** (`-Cleanup`): ACCOLTO.
  - Prende mutex e `Lock-LabSiteTests`, ma non il controllo di allineamento.
  - Riscrive i `$siteFiles` dal repository invece di cancellarli.
  - `exit 1` se una scrittura fallisce o se il rollback non risponde OK.
  - Rimette `NoPromo` dalla fotografia, mai dall'id 9990114.
- **B4** (`NoPromo`): ACCOLTO.
  - Candidati con `a.NoPromo = 0` esatto.
  - Fotografia `ks_feedengine_nopromo` (id e valore) presa prima dell'UPDATE; ripristino con JOIN.
- **B5**: ACCOLTO. `$fixtures = $true` prima del lotto. Le tabelle di fotografia si ripristinano solo se esistono.
- Nuovo, mio: oggi il lotto fa `DROP TABLE IF EXISTS ks_feedengine_trick`. Dopo un'interruzione cancellerebbe la fotografia rimasta. Ora il test rifiuta l'avvio se la tabella c'e.
- **C1** (vetrina: guardia prima della fotografia `:26`): ACCOLTO.
- **C2** (oracolo): ACCOLTO, come funzioni nuove in `Test-LabSiteGuard.ps1` che tolgono i commenti. Non si usa `Test-GuardPosition`, che senza `Sync-Site` darebbe rosso.
- **C3** (marcatore `ks_feedengine_mig` creato prima del forward; `-Cleanup` annulla la migrazione solo se lo trova): ACCOLTO.
- `Sql-Failed` riconosce anche `LAB_BUSY_TIMEOUT`: ACCOLTO (una riga).
- RIMANDATI in coda (riga del registro):
  - il runner non passa `-Lab` ed e lento sul feed (`-TimeoutSec 1800`, gia scritto nell'intestazione del feed);
  - i test che scrivono senza guardia;
  - unificare il mutex col lucchetto;
  - il controllo dell'`Invoke-Sql` della vetrina;
  - il logo non tracciato in caso di interruzione.

  Non e una decisione del PO: e un limite dichiarato.

## Manifest
- `Tools/Test-VetrinaInternaScreen.ps1`, `Tools/Test-ExportFeedEngine.ps1`, `Tools/Test-LabSiteGuard.ps1`;
- registro, Masterplan, `docs/decisioni/LAB-WRITERS-LOCK-1A.md`.

## Oracolo (`Test-LabSiteGuard.ps1`)
- **Sorgente**, righe di commento escluse:
  - guardia caricata e chiamata con `$siteFiles` prima della fotografia e del primo `try`;
  - nel feed il rifiuto sta prima di `try {` e `-Cleanup` usa il lucchetto;
  - filtro `a.NoPromo = 0` e nessun `COALESCE(a.NoPromo`;
  - nessun `9990114`;
  - `$fixtures = $true` prima del lotto.
- **Comportamento** (`-Lab`):
  - con il lucchetto tenuto da questo processo, vetrina, feed e feed `-Cleanup` escono 1 con `LAB_BUSY`;
  - restano invariati lo SHA dei file del sito dei due test, la cartella `export`, le tabelle `ks_*`/`export_opzioni`, il conteggio delle offerte 9990101-9990140, l'impronta di `NoPromo` e `CHECKSUM TABLE vetrinainterna`;
  - con una cartella `export` sentinella e il lucchetto libero, il feed esce 1 e la sentinella sopravvive.
- **Mutanti sul testo:** guardia commentata; guardia dopo il `try`; `COALESCE`; id 9990114; `$fixtures` dopo il lotto; `-Cleanup` senza lucchetto.
- **Mutante di comportamento:** controllo della cartella spostato dentro il `try`; la sentinella va persa e il mutante muore.

## Criterio di successo e limiti
- Prova rossa prima, verde dopo; mutanti uccisi.
- Un giro reale verde di vetrina e feed sul LAB allineato, con il LAB rimesso: impronta uguale.
- Limite: i test che scrivono senza guardia restano non coordinati con questi due, tranne che tramite il mutex.
