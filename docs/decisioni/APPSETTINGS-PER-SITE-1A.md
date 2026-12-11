# Decisione APPSETTINGS-PER-SITE-1A — web.config identico per tutti i negozi

Livello L, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5.

## Punti
- ACCOLTO `configSource="appSettings.config"` (entrambi). Misura (.NET 4.8, configurazione mappata): con `configSource` e file assente `GetSection('appSettings')` da «Impossibile aprire il file configSource»; con `file=` e file assente si leggono solo le voci in linea, in silenzio. SCARTATA la motivazione «Hardening si spegne»: `KeepStoreHardeningModule.vb:46,49` torna True senza chiave (entrambi i revisori). Se il sito con il file mancante si ferma o ripiega sui valori predefiniti (i consumatori intercettano l'errore) NON e misurato su IIS: la procedura dice di creare il file prima di aprire il sito e lo script lo controlla.
- ACCOLTO filtro positivo (ChatGPT BLOCCANTE, Opus CONSIGLIATO): si toccano solo i `web.config` che hanno gia `<connectionStrings configSource="connectionStrings.config" />` (negozi KeepStore gia passati all'altro script); con `-AllIisSites` gli altri sono IGNORATO, con `-SitePath` STOP.
- ACCOLTO controllo dell'impronta del `web.config` subito prima della sostituzione (ChatGPT BLOCCANTE, Opus CONSIGLIATO): diverso dal piano = ERRORE senza scrivere.
- ACCOLTO ripristino: il manifest registra anche l'impronta del file creato; `-Restore` rifiuta se `web.config` o `appSettings.config` sono cambiati (il PO cambiera tema e interruttori); cancellazione con errore visibile.
- ACCOLTO token di audit (ChatGPT BLOCCANTE, Opus CONSIGLIATO: audit spento per default, `sitemap.aspx.vb:82`, impatto basso): nella procedura del negozio nuovo «`KeepStore.Sitemap.Audit.Token`: nuovo o vuoto, mai copiato». Il modello non lo contiene.
- ACCOLTO precompilazione: con `configSource` le chiavi vengono da `appSettings.config.example` (obbligatorio, almeno una chiave), come il ramo delle connessioni (`Test-KeepStorePrecompileSafe.ps1:188-195`).
- ACCOLTO (Opus c.2) prova dello scopo: ogni riga FATTO / GIA FATTO stampa l'impronta (16 cifre SHA-256) del `web.config`; impronte uguali = file identici. Uscita: numero di voci e impronta dell'insieme, mai chiavi con valori ne valori.
- ACCOLTO `.gitignore` e guardia per `appSettings.config` a ogni livello e maiuscola; `appSettings.config.example` non privato.
- SCARTATO portare gli stessi controlli nello script delle connessioni (Opus OPZIONALE): gia eseguito sui 4 negozi, nessun uso previsto.
- SCARTATO togliere `KeepStore.Sitemap.MaxUrlsPerPart` (nessun lettore): innocua, fuori scopo.
- NON VERIFICABILE: ricaricamento senza riciclo; la procedura dice di riciclare il pool dopo ogni modifica di `appSettings.config`.

## Piano
`Tools/Set-KeepStoreAppSettingsFile.ps1` dalla struttura di `Set-KeepStoreConnectionStringsFile.ps1` (simulazione, `-Apply`, `-SitePath`, `-AllIisSites`, prova su copia con insieme .NET chiave+valore in ordine, file prima del `web.config` con la DACL del `web.config`, temporanei `.config`, STOP per cifrata / `location` / ripetuta / `file=` / attributi / senza voci / `configSource` diverso / file diverso, `RIPRESA`, `GIA FATTO`); modello e `appSettings.config.example`; guardia, precompilazione, standard sezione 10, registro, Masterplan.

## Oracolo e mutazioni
`Tools/Test-AppSettingsConfigSource.ps1` (rosso prima). Mutazioni: `web.config` scritto prima del file; filtro positivo tolto; controllo d'impronta prima della sostituzione tolto; ripristino senza impronta del file; valore stampato.

## Limiti
Nessuna prova su IIS reale; altre differenze fra i `web.config` dei negozi si vedono solo dalle impronte stampate.
