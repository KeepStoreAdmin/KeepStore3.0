# Decisione SITE-PERF-2C2 — ricerca nel catalogo: stato dei riquadri dei filtri e «Solo disponibili» (M)

scelte usate: livello M | ChatGPT xhigh | revisore Opus | esecutore Opus 5.5

| Punto | Esito | Prova |
| --- | --- | --- |
| Causa: con `q` i `DataListN_PreRender` non scattano (`ksFilters` invisibile quando il PreRender lo visita), il binding differito non applica visibilita e stato | ACCOLTO (entrambi) | `articoli.aspx.vb:275-278`, `:1576`, `:1441-1446`, `:1580-1589`, `:1927-1950`; LAB `?q=cavo&mr=391`: Marche chiuso senza «(1) Scelti», Tipologie/Gruppi/Sottogruppi visibili con 0 voci |
| H1 metodo comune per elenco (visibilita DataList + riquadro + `ApplyFacetState`), chiamato dai PreRender e dopo il binding differito | ACCOLTO | stesse coppie di `:1927-1949`, `"tipologie"` minuscolo (`LookupCatalogDescriptions` `Case "tipologie"` `:3105`) |
| Chiamata in `lvProdotti_PreRender` dopo `BindDeferredCatalogSideFilters()`, metodo estratto invariato (Opus OPZIONALE) | ACCOLTO | i banchi `CatalogMobileFilterBatch.test.cjs:143-147` e `Test-CatalogVariantFacetAlternatives.ps1:87` estraggono quel metodo |
| H3 (DataBound o `Page_PreRender`) | SCARTATO (entrambi) | `lvProdotti` si lega nel proprio PreRender, dopo `ksFilters`; anticipare cambia l'ordine di SEO e recenti (`:3858-3866`) |
| H2 idempotenza; classe attiva mai tolta | ACCOLTO come limite | input invariati nella richiesta (`:1981`) |
| Query in piu | SCARTATO il rischio | `BindActiveFilters` in LoadComplete riempie gia `CachedFacetLabels` (`:3023`); con selezione vuota nessuna query |
| «Solo disponibili» con la ricerca non si toglie (Opus c1) | ACCOLTO nello stesso task (stessa causa) | LAB 1280: `?q=cavo&disponibile=1` clic sulla spunta -> resta 529 risultati e `disponibile=1`; `?st=11&disponibile=1` -> 66 -> 138. `CheckBox.OnPreRender` non gira, quindi niente `RegisterRequiresPostBack`; correzione: registrarla nel percorso differito se visibile e abilitata |
| Tipologie vuote con `?q=cavo&mr=391` mentre i 3 articoli hanno tipologia 476 (Opus c2) | RIMANDATO (nuova riga di registro) | LAB SQL: 20268/20272/21530 TipologieId 476; `?mr=391` tp 2, `?q=cavo&mr=297` coerente: difetto della query con ricerca, altra famiglia |
| Baseline di `Test-SitePerf2C` rifiuterebbe la correzione su `?q=cavo` (BLOCCANTE di validazione, entrambi) | ACCOLTO | nuova fotografia della stable dopo questo task; il nuovo test usa la regola dello stato, non l'uguaglianza |

**Piano.** `articoli.aspx.vb`: `ApplyFacetSection(list, section, literal, key, table)`; i quattro PreRender lo chiamano; nuovo `ApplyDeferredCatalogSideFilterState()` (quattro sezioni + `Page.RegisterRequiresPostBack(CheckBox_Disponibile)` se visibile e abilitata) chiamato in `lvProdotti_PreRender` subito dopo `BindDeferredCatalogSideFilters()`. Nessun altro file del sito.

**Manifest.** `articoli.aspx.vb`, `Tools/Test-CatalogSearchFacetState.ps1` (nuovo), documenti (registro, Masterplan, `docs/decisioni/SITE-PERF-2C2.md`).

**Oracolo.** Sorgente: coppie dei quattro PreRender, chiamata dopo il binding differito, registrazione della casella. Mutanti: chiamata tolta, chiamata prima del binding, letterali tp/gr scambiati, «Tipologie» maiuscolo, `section.Visible` omesso, registrazione tolta. LAB 1280: regola dello stato su ogni riquadro (nessun riquadro con 0 voci; aperto se scelta, genitore evidenziato, Marche/Tipologie o al massimo 8 voci; `data-ks-server-active` = scelta; titolo «(n)» e «Scelti:» con la scelta) su `?q=cavo`, `&mr=391`, `&tp=479`, `&gr=66`, `&sg=8` e sulle pagine senza ricerca; «Solo disponibili» tolta con ricerca -> meno filtri e piu risultati; ricerca senza risultati: pannello assente. 390: scelta provvisoria e Annulla su `?q=cavo&mr=391` -> torna «(1) Scelti: EZVIZ» con la classe. Correlati: `Test-SitePerf2C -Lab` con nuova fotografia (senza ricerca invariato), `Test-CatalogListUx2A`, `Test-SitePerf2A`.

**Successo.** Con la ricerca i filtri si comportano come senza: riquadro scelto aperto con numero e nomi, niente riquadri vuoti, «Solo disponibili» si toglie. **Limiti:** LAB, un solo database; telefono senza dispositivo vero.

## Esito

A, SOURCE (06/12/2026). `Tools/Test-CatalogSearchFacetState.ps1` rosso sulla stable 510675c4 (sorgente; LAB: 4 pagine con ricerca e «Solo disponibili»), verde dopo con 6 mutanti; LAB tutto verde, «Solo disponibili» con la ricerca 529 -> 1379 risultati, Annulla a 390 torna a «(1) Scelti: EZVIZ». All'apertura del pannello sul telefono il titolo provvisorio non ha il nome perche EZVIZ manca dall'elenco (riga CATALOG-SEARCH-FACET-COUNT-1A). `Test-SitePerf2C -Lab` contro la fotografia della stable: differiscono solo i riquadri di `?q=cavo` (GET e POST, 1280 e 390), voci ed elenchi uguali. Correlati: `Test-CatalogListUx2A`, `Test-CatalogNavigationFilters`, `Test-SitePerf2A` (anche `-Lab`), `Test-SitePerf2C`, `Test-CommercialPromotionVariantQty1Parity` verdi; `Test-CatalogVariantFacetAlternatives` fallimento noto. Non pubblicato: file `articoli.aspx.vb`.
