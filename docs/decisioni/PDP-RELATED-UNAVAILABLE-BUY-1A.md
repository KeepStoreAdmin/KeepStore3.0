# Decisione PDP-RELATED-UNAVAILABLE-BUY-1A (05/12/2026)

Livello L (pulsanti del carrello nella scheda prodotto), ChatGPT xhigh, revisore Opus completo, esecutore Opus 5.5. Base d38461c4. Misure: `01-misure.txt` (12229 nei «Visti di recente» della 19913, pulsante attivo, clic -> «Prodotto non aggiunto»), `03-simili.txt` (10704: 9 schede «Non disponibile» su 10 nei «Simili», 16346: 9 su 10, tutte con il carrello attivo), `02-simili.sql` (categorie con pochi disponibili, sola lettura).

| Punto | Esito | Prova |
| --- | --- | --- |
| Soglia netto < 1, non `IsAvailable` (entrambi) | ACCOLTO | `AvailabilityDisplayHelper.vb:241` (`> 0`); `item.AvailableQty` dalla stessa riga (`articolo.aspx.vb:1280`) |
| TCid 0 conservato, carrello a -1 (ChatGPT BLOCCANTE, Opus CONSIGLIATO) | ACCOLTO come guardia, non bloccante | `SafeInt` lascia 0 (`:1223`), il carrello normalizza <=0 a -1 (`CartMutationService.vb:995`, `CartMutationIdempotencyService.vb:751`); LAB: nessun TCid 0 ne in vista ne in giacenze (`UNAVAILABLE-BUY-BUTTON-1A/02-parita.txt`). Regola: spento solo con `Tcid = -1 OrElse Tcid > 0`; con 0 resta il pulsante di sempre e decide il carrello. Nessuna colonna, nessuna migrazione |
| Ordinamento non e una garanzia (entrambi) | ACCOLTO | `03-simili.txt`: 9 su 10 non disponibili nei Simili |
| Tre template (entrambi) | ACCOLTO | `articolo.aspx:635,726,837`: stesso markup con `Eval` di attributi, classe, nome e tooltip; controllo di sorgente su tutti e tre |
| Anteprima rapida (entrambi) | ACCOLTO | `data-ks-purchasable='0'` in `BuildActionDataAttributes` (`:1332-1353`); lo script della PR 770 la gestisce (`keepstore-product.js` `setCartButtonState`); `CompareAttrs` riceve lo stesso testo, innocuo (Opus c4) |
| CSS: hover `!important` (0,5,0) e `span.text-white` dell'anteprima (entrambi) | ACCOLTO | `product-ui.css:2166-2170`, `Page.master:296`: in `ks-pdp-unavailable.css` selettori `html body ... button.ks-card-buy-unavailable` (+ `:hover`/`:focus`/`:active`, discendenti, pseudo-elementi) e il blocco `#quickView` del catalogo; versione in `articolo.aspx` e in `Test-PdpUnavailableBuyButton.ps1:61` |
| `Test-PdpUx2A` fissa il markup (Opus c1) | ACCOLTO | `Tools/Test-PdpUx2A.ps1:46`: regex aggiornata |
| `type="button"` (Opus OPZIONALE) | ACCOLTO | `QuickNativeCartAttributes` porta anche `type`: `type='submit'` + invio oppure `type='button' disabled aria-disabled` |
| Articolo corrente e «Spesso acquistati insieme» (Opus c3) | SCARTATO (nessun ramo) | il gruppo usa un pulsante proprio (`articolo.aspx:332-359`) e `IsBundlePurchasable` |
| HOME e confronto con netto frazionario (entrambi) | RIMANDATO | nuova riga di registro COMPARE-HOME-FRACTION-BUY-1A (`CompareCommercialSnapshotProvider.vb:337`, `Default.aspx.vb:1121`) |

Piano: `articolo.aspx.vb` (`RelatedCartUnavailable` condivisa, tre proprieta di testo e classe in `RelatedItem`, attributi in `FinalizeRelatedItem`, `data-ks-purchasable` in `BuildActionDataAttributes`), `articolo.aspx` (tre pulsanti, versione del CSS), `ks-pdp-unavailable.css`.
Manifest: questi file, `Tools/Test-PdpRelatedUnavailableBuy.ps1` (nuovo), `Tools/Test-PdpUx2A.ps1`, `Tools/Test-PdpUnavailableBuyButton.ps1`, registro, Masterplan, `docs/decisioni/PDP-RELATED-UNAVAILABLE-BUY-1A.md`.
Oracolo: sorgente (regola, tre template, attributi, CSS) + LAB (1280 e 390, anonimo): 10704 Simili con le schede «Non disponibile» disabilitate senza invio, nome «Non disponibile», clic vero senza navigazione e carrello vuoto, sfondo grigio atteso e invariato al passaggio del mouse; scheda disponibile dei Simili invariata con aggiunta riuscita; 12229 nei recenti della 19913 disabilitato; anteprima non disponibile -> disponibile (attributi d'invio ripristinati) -> non disponibile.
Mutazioni: M01 soglia `IsAvailable`, M02 guardia TCid tolta, M03 un template con l'attributo fisso, M04 anteprima senza `data-ks-purchasable`, M05 `form` nel ramo disabilitato.
Limiti: LAB azienda 1 senza varianti positive e senza netti frazionari (soglia provata sul sorgente), Correlati senza articoli non disponibili sul LAB (solo sorgente), nessun lettore di schermo vero.

## Esito

A, SOURCE (05/12/2026). `Tools/Test-PdpRelatedUnavailableBuy.ps1` rosso sulla stable d38461c4 (3 controlli di sorgente), verde dopo: 8 controlli di sorgente con 5 mutanti, 33 nel LAB a 1280 e 390. Aspetto controllato con uno screenshot a 390 (carrello grigio sulla scheda «Non disponibile», rosso sulla disponibile). Test correlati verdi (`Test-PdpUx2A`, `Test-PdpUnavailableBuyButton`, `Test-RelatedCardsCompactSpacing`, `Test-PdpBuyBar`, `Test-PdpSections`, `Test-PdpUx2B`, `Test-PdpUx2C`, `Test-PdpAddOpensMiniCart`, `Test-PdpNoPlaceholderClaims`, `Test-PdpBundleTotal`, `Test-CatalogUnavailableBuy`). Non pubblicato: file `articolo.aspx`, `articolo.aspx.vb`, `Public/assets/keepstore/css/ks-pdp-unavailable.css`.
