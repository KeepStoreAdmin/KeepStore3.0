scelte: livello M (salito da S: revisione completa) | ChatGPT xhigh (eseguita) | revisore Opus (eseguito) | esecutore Opus 5.5

# Decisione LAB-TESTS-BASELINE-REFRESH-1A

## Verificati da CODE
- `Default.aspx.vb:3127-3128`: `data-src` a fine riga, `data-ks-hover-full` sulla riga dopo, senza `<img` (buco: togliere solo quell'`EncodeAttr` lascia verde).
- `Test-TypeScale -SkipMutants` sul LAB: «insieme» `#1F2933` (regola PDP-UX-2C, `product-ui.css:2302`, non 2A); carrello 0 titoli, `carrello` LAB senza righe di PROVA (`LoginId 2154`).
- `carrello`: solo `id` e `DataOra` NOT NULL (default), nessun trigger; righe autenticate reali con `SessionId ''`, `TCId -1`, `NListino` = listino dell'utente (PROVA 7). INSERT del sito: `CartMutationService.vb:779`.
- `Test-TypeScale` senza `Enter-LabSiteTest` (`Test-LabSiteGuard.ps1:161` non lo elenca), chiude gli Edge `ks-edge-` e riscrive file del sito LAB.
- Riga 32532 fissata a 11/7/0 anche in `Test-AvailabilityFraction:87`, `Test-CatalogSearchAvailabilityScore:51` (con 21070), `Test-WishlistStockDisplay:106`; ripristini a valori fissi; `Invoke-Sql` ignora l'uscita del client (`KeepStoreLabSiteHttp.ps1:16-23`).

## Punti
- **Perimetro: SPEZZATO.** Cinque test sulla riga 32532 sono una famiglia sola (fotografia con `QUOTE`, ripristino dai valori letti, `Enter-LabSiteTest`, uscita del client controllata): riga nuova **LAB-STOCK-FIXTURE-1A** nel registro. Qui: `Test-ProductImageUrlSafety` e `Test-TypeScale` (le due righe di `known-baseline-failures`).
- **Livello L (ChatGPT): SCARTATO.** Il diff tocca solo `Tools/`; nessun codice del carrello del sito (Opus concorda). Salito a M.
- **BLOCCANTE immagini: ACCOLTO.** Scansione dell'intero corpo della funzione: ogni `(src|data-src|data-ks-hover-full|srcset)='").Append(` deve proseguire con `EncodeAttr(`; almeno un `<img ` e tanti `src='").Append(` quanti `<img `. Mutazioni: una per OGNI attributo URL (tolto un solo `EncodeAttr(`), piu quella esistente.
- **Titoli scheda: ACCOLTO.** Attesa `#1F2933`, 14/600. M08 = classe `ks-pdp-card-title` tolta.
- **BLOCCANTE carrello (entrambi): ACCOLTO con SQL, non con l'acquisto dal browser** (Opus). Prima del ciclo: `MAX(id)` di `carrello`; una riga per PROVA (articolo con netto >= 1 nel magazzino 1, `TCId -1`, fuori da 20063/14147/21959, primo per id) con guardia `@@server_uuid`; id letto e > massimo. `finally` esterno: `DELETE ... id > max AND LoginId = 2154` con guardia, poi righe di PROVA uguali a prima (altrimenti fallimento). Uscita del client controllata. «Visti di recente»: misurato all'esecuzione (ripiego sul catalogo).
- **BLOCCANTE esclusivita: ACCOLTO.** `Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath` prima di `try`, Sync ed Edge; `Test-TypeScale` aggiunto a `Test-LabSiteGuard.ps1:161`.
- **Attestazione sito -> LAB: ACCOLTA** dal fatto: la riga inserita con lo strumento del LAB compare nella pagina (testata del carrello); se non compare, fallimento.
- **Intestazione «sola lettura»: ACCOLTO** (gia falsa per `Visite`): testo corretto.
- **Visite di `articoli`: DICHIARATO** come effetto del sito, non ripristinato (gia oggi).
- `known-baseline-failures`: righe tolte solo dopo PASS completo con le mutazioni.

## Manifest
`Tools/Test-ProductImageUrlSafety.ps1`, `Tools/Test-TypeScale.ps1`, `Tools/Test-LabSiteGuard.ps1`, `Tools/known-baseline-failures.txt`; registro (riga spezzata e nuova), Masterplan, decisione.

## Oracolo
- Immagini: rosso oggi (`NO_SRC_APPEND`), verde dopo; mutazioni per attributo uccise (compreso `hoverFull`).
- TypeScale: rosso oggi; verde dopo con le 12 mutazioni; carrello di PROVA e file del LAB come prima.
- `Test-LabSiteGuard` verde con TypeScale nell'elenco; mutazione: guardia spostata dopo `try` -> rosso.

## Limiti
Dati del LAB ancora necessari: prima scheda di `inpromo=1` con «Spesso acquistati insieme». I cinque test della riga 32532 restano fermi fino a LAB-STOCK-FIXTURE-1A.
