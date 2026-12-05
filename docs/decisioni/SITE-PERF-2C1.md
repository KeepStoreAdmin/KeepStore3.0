# Decisione SITE-PERF-2C1 — pannello Filtri del catalogo piu leggero (L)

scelte usate: livello L | ChatGPT xhigh | revisore Opus | esecutore Opus 5.5

| Punto | Esito | Prova |
| --- | --- | --- |
| H1 togliere il rientro dai 4 ItemTemplate | ACCOLTO | rientro 356 B per voce (48+52+56+56+52+48+44), ~196 KB su 550 voci (`?disponibile=1`); lista grid con `span{display:contents}`, `br{display:none}`, link flex (`catalog-ui.css:229-246`, `:1227`): gli spazi non si disegnano |
| Conservare l'a capo, nessuno spazio dopo `<span>` (C ChatGPT, C Opus) | ACCOLTO | `catalog-ui.js:924` cerca in `textContent` (campo search senza a capo: risultati uguali), `:965` e `:426` leggono `span.firstChild`; separatore fra nome e numero per i lettori di schermo |
| Tag `<a>` su una riga identica (Opus) | ACCOLTO | `Test-CatalogNavigationFilters.ps1:37`, `Test-CatalogListUx2A.ps1:60-61` |
| H2 `EnableViewState="false"` sui 4 DataList | ACCOLTO | rilegati sul postback: `BaseDataList.OnInit`/`RequiresDataBinding` e `CaricaArticoli` in LoadComplete riscrive i SelectCommand (`articoli.aspx.vb:617-624`, `:1282-1323`); `Items.Count` nei PreRender (`:1927-1949`) dopo `EnsureDataBound`; ricerca: `DataBind` espliciti (`:1585-1589`) invariati |
| `EnableViewState` e non `ViewStateMode` (C ChatGPT) | ACCOLTO | `Test-SitePerf2A.ps1:45` conta una sola `ViewStateMode="Disabled"` |
| ViewState di `ksFilters` resta acceso | ACCOLTO | `CheckBox_Disponibile` e tendine lette sul postback (`:1184`) |
| H3 `FormView1` invariato | ACCOLTO | `TitoloCategoria` (`:1917`) letto da `:1058` |
| H4 Literal al posto dei DataList; ViewState delle `sds*` | RIMANDATO | piu rischio, guadagno piccolo |
| BLOCCANTE: prova del POST senza redirect (ChatGPT, Opus) | ACCOLTO | misurato sulla stable: POST prezzo non valido e aggiunta senza spunte su `?disponibile=1`, `?q=cavo`, `?st=16&ct=86` (`03-baseline.json`) |
| Cambio atteso: POST su pagina con elenchi vuoti (Opus c1) | ACCOLTO, dichiarato | stable `?st=16&ct=86` POST: `facetGruppi`/`facetSottogruppi` aperti con 0 voci (GET: assenti) per `Visible=False` salvato nel ViewState; con H2 il POST torna uguale al GET |
| Ricerca `q` senza `ApplyFacetState`; doppia query `sdsGruppo`; lavoro dopo il redirect di successo | RIMANDATO (coda SITE-PERF-2C, misurato `data-ks-server-active` vuoto su `?q=cavo`) | fuori dalla famiglia del task |

**Piano.** `articoli.aspx` soltanto: nei quattro `<asp:DataList>` aggiungere `EnableViewState="false"`; nei loro `ItemTemplate` le stesse 6 righe di oggi senza rientro, a capo fra le righe. Nessun cambio a `.vb`, CSS, JS.

**Manifest.** `articoli.aspx`, `Tools/Test-SitePerf2C.ps1` (nuovo), documenti (registro, Masterplan, `docs/decisioni/SITE-PERF-2C1.md`).

**Oracolo.** `Tools/Test-SitePerf2C.ps1`: S01 attributo sui 4 DataList, `ksFilters` invariato; S02 righe del modello uguali a oggi senza rientro. Mutanti: M01 tipologie di nuovo nel ViewState, M02 rientro rimesso, M03 spazio dopo `<span>`, M04 `ViewStateMode`, M05 href alterato, M06 ViewState spento su `ksFilters`. LAB (`-BaselineFile 03-baseline.json`): HTML di `?disponibile=1` <= 700.000 B e ViewState <= 80.000 caratteri (stable 854.687 / 106.524); 5 pagine a 1280 e 390 con voci (chiave, valore, href, classe, aria-current, testo normalizzato), riquadri ed elenchi uguali alla stable; geometria delle prime voci (a 390 a pannello aperto) e ricerca nei filtri uguali; POST prezzo e aggiunta: esito mostrato, voci uguali al GET della stessa pagina; nessun errore JavaScript. Correlati: `Test-SitePerf2A -Lab`, `Test-CatalogListUx2A`, `Test-CatalogNavigationFilters`.

**Successo.** circa 200 KB in meno di HTML e 30+ KB di ViewState sul catalogo grande, nessuna differenza visibile o funzionale salvo il riquadro vuoto del POST che sparisce. **Limiti:** LAB, un solo database; nessun lettore di schermo vero; produzione non compressa (decisione PO).

## Esito

A, SOURCE (05/12/2026). `Tools/Test-SitePerf2C.ps1` rosso sulla stable e65d9b35 (S01, S02), verde dopo con 6 mutanti; LAB con `-BaselineFile` (fotografia della stable, POST compresi): tutto uguale, `?disponibile=1` 854.687 -> 584.615 B, ViewState 106.524 -> 32.252; POST su `?st=16&ct=86` ora uguale al GET (riquadri vuoti spariti). Correlati: `Test-SitePerf2A` (anche `-Lab`), `Test-CatalogListUx2A`, `Test-CatalogNavigationFilters`, `Test-CommercialPromotionVariantQty1Parity` verdi; `Test-CatalogRangeFacetAlias`, `Test-CatalogVariantFacetAlternatives`, `Test-CatalogVariantFacetParity` fallimenti noti. Non pubblicato: file `articoli.aspx`.
