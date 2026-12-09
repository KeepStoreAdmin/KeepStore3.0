scelte: livello M | ChatGPT xhigh | revisore Opus completo | esecutore Opus 5.5 high (invariate)

# Decisione LAB-SITE-WRITERS-1A (livello M, base c2113cef, 09/12/2026)

## Punti (verificati sul codice)
- Censimento: 277 `Tools/Test-*.ps1` (non 162), 46 nominano e scrivono il sito LAB, 30 con guardia, 16 senza. ACCOLTO (ChatGPT e Opus).
- `.Site.ps1` non e un test autonomo (`$SitePath` vuoto, :5): 15 ingressi; `.Site.ps1` NON si tocca (il runner lo lancerebbe da solo); controllo testuale: il padre lo include dopo la guardia e i suoi file propri sono uguali a `.Site.ps1:7`. ACCOLTO.
- PaymentLogos: il ramo `elseif ($exit -eq 0)` e rifiutato da `Get-GuardPlaceFault`: si ristruttura il test (`if (-not $SkipLab) { guardia; if ($exit -eq 0) {...} }`, `$labOwn` assegnata prima). ACCOLTO, nessun allargamento del controllo.
- ExportFeedExamples: la parte B scrive oggi senza blocco (`ALTER TABLE exportcampi` :271, cancellazione dei campi :115): mutex, una sola `Enter-LabSiteTest`, poi l'identita, prima di :107, per tutte le modalita. ACCOLTO.
- `-Cleanup` solo col lucchetto (ChatGPT D3): SCARTATO per questo test: tocca solo il DB e i file di `.Site.ps1` sono propri (nessun LAB_NOT_ALIGNED dopo un'interruzione); una sola guardia come vuole il controllo (:298).
- Export Repair e SqlParams ripristinano nel `finally` anche senza il mutex (Repair :531, SqlParams :264): rifiuti (mutex o guardia) prima del `try` con rilascio ed `exit 1`; fotografie del sito dopo la guardia (Repair :27-28 spezzato, SqlParams :20). Amazon: mutex fuori dal `try`. ACCOLTO.
- TikTok: `web.config` fra i file propri inutile (escluso da guardia :20 e Sync): SCARTATO. Controllo prima della fotografia: se il `web.config` del sito contiene gia `KeepStore.TikTokPixel.Enabled` (Kill precedente) il test rifiuta. ACCOLTO. Restringere `App_Code`: RIMANDATO (opzionale).
- Falsi verdi AST: `-SiteRoot` diverso e alias di `$SitePath` ACCOLTI (richiesto `-SiteRoot $SitePath` quando ci sono file propri; variabili assegnate da `$SitePath` prima della guardia trattate come file del sito); guardia caricata dentro `if ($false)`: SCARTATO (con `$ErrorActionPreference='Stop'` il test si ferma prima di scrivere).
- Impronta della parte 4 incompleta: ACCOLTO: file = unione dei file propri dei 15 piu `web.config`; DB = scadenza offerta 19524, aziende 9101-9107, tabelle `aziende_tiktok_pixel`/`vetrina_interna_chiavi`, CHECKSUM di `export`, `export_filtri`, `exportcampi`, `export_amazon`, numero di colonne di `exportcampi`. `LastWriteTime`: SCARTATO (opzionale).
- Rifiuti con `Close-LabSite` dove l'helper HTTP e caricato prima. ACCOLTO.
- Righe a parte (RIMANDATO): LAB-GUARD-COVERAGE-1A (circa 20 test con guardia non controllati da Test-LabSiteGuard); EXPORT-EXAMPLES-CAMPI-CLEANUP-1A (il finally cancella i 4 campi anche se c'erano prima).
- Parte 4 rossa anche sulla stable: Test-StaySignedIn si ferma al controllo B1 sul sorgente prima del LAB (known-baseline-failures.txt:49, verificato su worktree pulito c2113cef): nota come per il B8 di Test-AuthAttemptLimit. ACCOLTO.
- Misure: LAB allineato (`LAB_SYNC_PLAN diff=0 missing=0 labonly=0`).

## Piano e manifest
M: 15 `Tools/Test-*.ps1` (CartRecentLayout, CartRecentPrice, MobileHeader, MobileMenu, NewsletterConfirmation, PaymentLogos, PdpCollapsible, PdpNoPlaceholderClaims, PriceStatesSurfaces, TikTokPixel, VetrinaInterna, ExportAmazonClosed, ExportFeedExamples, ExportFeedRepair, ExportSqlParams), `Tools/Test-LabSiteGuard.ps1`. Docs. Nessun cambio a guardia, Sync, runner, `.Site.ps1`.

## Oracolo
1. Prima rosso: i 15 nella lista `$siteWriters` (unita a `$accountWriters`): la parte sorgente di Test-LabSiteGuard fallisce per i 15. Poi verde.
2. Mutanti per ognuno (meccanismo esistente: tolta, commento, in fondo, dentro il try, dentro if ($false), dopo browser/chiusura Edge, file propri sbagliati) piu nuovi: `-SiteRoot` sbagliato, scrittura via alias prima della guardia, padre che include `.Site.ps1` prima della guardia, file propri del padre diversi da `.Site.ps1:7`.
3. Parte 4 dal vivo: col lucchetto i 15 escono 1 con LAB_BUSY, impronta estesa invariata.
4. Senza lucchetto: ExportSqlParams, PdpCollapsible e TikTokPixel passano come prima (non i tre gia in known-baseline).

## Limiti
I test diventano esclusivi nel runner. Lettori del sito senza lucchetto. Il controllo e sull'albero del codice: non prova ogni ramo.
