scelte: livello M | ChatGPT xhigh | revisore Opus completo | esecutore Opus 5.5 high (invariate)

# Decisione LAB-PROVA-READERS-1A (livello M, stable e05fd946, 09/12/2026)

## Punti (tutti verificati sul codice)
- Perimetro 10: SMENTITO da entrambi. Sei test col browser entrano come PROVA con `$testUser`/`Get-Secret` dell'helper
  (`KeepStoreLabSiteHttp.ps1:8,64`) e scrivono wishlist o descrizioni: CartMethodNames, CartShippingNumericRead, WishlistFormState,
  WishlistMobileCards, WishlistMultiAddButton, WishlistQtyEnter. ACCOLTO perimetro 16. Anche i lettori si disturbano fra loro
  (LoginSessionRenew:138 vuole NumeroAccessi +1; WishlistGroupBy:75/121 cancella e reinserisce le righe di PROVA): lucchetto per tutti.
- Criterio: `Tools/Test-*.ps1` senza guardia che caricano l'helper o definiscono `Get-Secret` e entrano come PROVA
  (`Invoke-Login`, `#MainContent_tbUsername`, segreto `smoke-8443-webuser-prova`). Esclusi e dichiarati: StorefrontPromotionParity
  (sola lettura SQL, opt-in `-EnableDirectParity`), `Get-KeepStoreStyleBaseline -WithUser` (strumento manuale: riga LAB-TEST-TOOLING-1A).
- Posizioni: WishlistGroupBy prima della riga 17 con i tre file (`$labOwnFiles`); SessionTimeoutPages dopo la validazione (22)
  e prima della chiusura degli Edge (141); CartShippingNumericRead con `ordine.aspx` in piu; CatalogDownload*, PrivatePagesNoStore,
  WishlistPriceDisplay, LoginSessionRenew dopo `$files` e prima della fotografia; DealProgress nel ramo `-not $SkipLab`, i cinque
  opt-in nel ramo `$Lab`, dopo l'helper. Dove l'helper e caricato: `{ Close-LabSite; exit 1 }` (cartella temporanea).
- Oracolo permissivo (4 falsi negativi): CONFERMATO da entrambi. Correzioni ACCOLTE: (1) la guardia ha solo antenati `if` ammessi
  (`-not $SkipLab`, `$Lab`, ramo else del controllo di disponibilita del LAB), mai ciclo, funzione o try; (2) comandi LAB = helper
  (Invoke-Sql/Http/Login, Get-Scalar, Send-AccountEdit) + tutte le funzioni del driver del browser + Stop-Process e Get-CimInstance
  + chiusura delle funzioni del test che le chiamano o fanno IO su `$site*`; (3) `-OwnFiles` = variabile attesa per test (tabella),
  assegnata prima. Mutanti nuovi: `if ($false)`, dopo `Start-KsBrowser`, dopo la chiusura degli Edge, dopo `Sync-Site`, variabile sbagliata.
- Parte 4 senza vincolo: CONFERMATO (Opus). Ora parte solo se i controlli di sorgente sono verdi; PrivatePagesNoStore incluso (SCARTATA
  l'esclusione: con la guardia verde esce LAB_BUSY prima di ogni fotografia). Impronta estesa: CHECKSUM TABLE wishlist, carrello,
  vettori, pagamenti; hash dei file dei 16; nessuna `ks-probe*` nella radice del sito.
- Runner che segna BASELINE ogni uscita non zero e test opt-in resi esclusivi senza `-Lab`: RIMANDATI alla riga LAB-TEST-TOOLING-1A
  (misura e correzione del runner, meccanismo diverso). Altri scrittori del sito (TikTokPixel riscrive web.config, CartRecentPrice,
  NewsletterConfirmation, VetrinaInterna): riga LAB-SITE-WRITERS-1A.

## Manifest
I 16 `Tools/Test-*.ps1` (solo guardia), `Tools/Test-LabSiteGuard.ps1`, documenti.

## Oracolo
Rosso prima: i 16 senza guardia. Verde dopo: AST su 28 test (anche Test-CookieValidationSite, PR 818, gia con la guardia); mutanti per test (tolta, commento, in fondo, try, if($false), browser,
Edge, Sync-Site, fotografia, variabile): 226 respinti; `-Lab` parte 4: 27 escono LAB_BUSY (AuthAttemptLimit fermo per B8), impronta uguale.
Un giro normale di WishlistGroupBy e CatalogDownloadFileName.

## Limiti
Runner (esclusivita e BASELINE) invariato; LoginSessionRenew ucciso dal runner puo lasciare un file del sito mutato (gia oggi).
