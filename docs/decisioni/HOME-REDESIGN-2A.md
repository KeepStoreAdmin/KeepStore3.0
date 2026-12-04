# Decisione HOME-REDESIGN-2A (04/12/2026, base 2ee4b4a0, livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Verificati sul codice: `Default.aspx:342` classi Bootstrap `position-absolute top-0 start-0 w-100` (!important); blocco inline `Default.aspx:96-109` (576-991 px, banner flex con testo in basso); `theme-overrides.css:606-610` `height:410px` su hero e side, `:702-710` `min-height:400px`, `:766` titolo bianco, `:3693` eyebrow chiaro; `styles.css:4834-4850` cover e zoom di `.hover-img`; `Page.master:40` versione fissa `20261119-compact-1a`; `carousel.js:53` inizializza ogni `.tf-sw-products`; Novita gia rail su telefono e tablet (`:3416`, `:3561`), due righe solo da 1200 px; fallback senza JS (`:1403-1419`) senza Novita. CODE in piu: l'azienda 1 del LAB ha 8 banner `Posizione=3`, la HOME ne mostra 1 (`GetHeroSlides`, nessuna decisione scritta): fuori scope, proposta al PO.

| Punto | Esito | Prova / motivo |
| --- | --- | --- |
| Cascata incompleta (C+O, BLOCCANTE) | ACCOLTO | tolte dal markup le classi assolute, `hover-img`, `banner-image-product-4 style-2`, `wow fadeInUp` dello slider; blocco nuovo in coda a `theme-overrides.css` azzera height/min-height degli antenati; blocco inline 96-109 senza le regole del banner; colori e focus scuri sul pannello |
| Versione CSS (C+O, BLOCCANTE) | ACCOLTO | regole in `theme-overrides.css`, nuova versione in `Page.master:40` (entra nel manifest), S10 di Test-HomeVetrinaDesktop aggiornato |
| CLS (O, BLOCCANTE) | ACCOLTO | `width`/`height` reali letti dall'intestazione del file locale, in cache (dipendenza dal file); remoto o errore: classe con `aspect-ratio:1200/560` e `object-fit:contain` |
| Oracolo (C+O, BLOCCANTE) | ACCOLTO | parte sorgente sempre attiva con mutazioni; ordine per `top`; `elementFromPoint` sul pulsante; rapporto del contenuto; immagine larga 1490x202 sostituita nel browser; modo `full` con righe di prova sul LAB poi cancellate |
| 18 reparti, non 16 (C+O) | ACCOLTO | parole del PO «quei reparti entrano nella griglia»: tutti i 18 gia selezionati; aspetto dell'ultima riga = task 2B |
| Conservare `HomeHeroCtaText` (C) | ACCOLTO | il pulsante resta quello calcolato; esce solo «Contattaci» |
| Intro nell'ordine (C) | ACCOLTO | `HomeIntroSection` resta subito dopo l'hero (stesso posto quando manca il banner) |
| Togliere binding 364-374, 438-439 (C) | ACCOLTO | via repeater, proprieta e `HomeSectorMicrocopy` se resta senza chiamanti |
| Novita distinguibili, S02 specifico (O) | ACCOLTO | classe `ks-home-featured-rail`; S02 cerca nel solo `HomeLegacyBestSection` |
| Fallback senza JS per Novita (O) | ACCOLTO | aggiunte alle regole `:not(.swiper-initialized)` |
| Modo `full` (O) | ACCOLTO | hero intera in alto, side banner in una fila sotto (2 colonne, 1 sotto 576 px); testo dei side banner invariato (F, escluso) |
| Banner molto larghi sul telefono (O) | ACCOLTO come limite | si mostrano interi (striscia) con il testo sotto: nessuna immagine inventata; immagine dedicata al telefono = proposta futura |
| Ancora della guida su iOS (O) | RIMANDATO | provata in Chromium dopo 3 s; iOS non disponibile: limite dichiarato |
| ShoppingAssistant.test.js:1118 (C+O) | ACCOLTO | aggiornato al nuovo ordine |
| Test-HomeAdaptiveExperience (C) | SCARTATO | gia fra i fallimenti noti (`known-baseline-failures.txt:21`) |
| Resolver diversi per lo stesso nome (C) | SCARTATO | `FilterRowsByResolvedImage` (`Default.aspx.vb:932`) riscrive il percorso risolto (Opus) |
| 52% (C) | ACCOLTO | 57%, corretto nel Masterplan |

**Piano.** (1) markup hero: link immagine in flusso, `img` con dimensioni reali, pannello testo (eyebrow, h1, un pulsante) fuori dal link; (2) ordine: Hero, Intro, Reparti, Categorie, Dal catalogo, Offerte, Guida, Novita, Piu scelti, Recenti, Chi siamo, Marche, nota IVA; (3) via `HomeCollectionSection`/`HomeBottomPromoSection`, griglia reparti fino a 18; (4) Novita swiper come i piu scelti; (5) CSS in coda a theme-overrides + versione; (6) test.
**Manifest.** `Default.aspx`, `Default.aspx.vb`, `Page.master`, `theme-overrides.css`; test `Test-HomeRedesign2A.ps1` (nuovo), `Test-HomeVetrinaDesktop.ps1`, `Test-HomeEditorialRelevance.ps1`, `Test-HomeNavigationRealAssortment.ps1`, `Test-HomeDeadCode.ps1`, `ShoppingAssistantProgressiveResults.test.js`; documenti.
**Oracolo e mutazioni.** Sorgente: classi assolute rimesse; `object-fit: cover` con altezza fissa; guida di nuovo seconda; sezione «altri reparti» rimessa; griglia reparti a 12; Novita di nuovo griglia; versione CSS invariata. LAB: L01-L11 a 360/390/430/768/1280, banner largo, modo `full`.
**Successo.** Banner intero e leggibile a ogni larghezza, ordine del PO, pagina piu corta, test correlati verdi. **Limiti:** LAB con segnaposto al posto delle foto, nessun dispositivo reale, iOS non provato, side banner con il testo sopra l'immagine come prima.
