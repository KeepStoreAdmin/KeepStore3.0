# Decisione COMPARE-HOME-FRACTION-BUY-1A (06/12/2026)

Livello L (pulsante del carrello), ChatGPT xhigh, revisore Opus completo, esecutore Opus 5.5. Base 8fb9da48. Difetto riprodotto sul LAB con una scrittura di prova ripristinata (18503, Giacenza 1, Impegnata 0,5): HOME «In arrivo» con «Acquista» attivo, confronto con «Aggiungi»; il carrello accetta solo pezzi interi (`cart_add.aspx.vb:373`) con netto >= quantita (`OrderInventoryAvailabilityService.vb:200`).
Misure LAB (01-07): 0 giacenze frazionarie, 0 impegnate negative, 0 righe `articoli_giacenze` con TCId 0 (316 righe della vista con TCid NULL, normalizzate a -1), 0 trigger e 0 colonne `ON UPDATE` su `articoli_giacenze`, UUID del LAB attestato, la vista del confronto prende il magazzino 1 (0 differenze su 4337 righe).

| Punto | Esito | Prova |
| --- | --- | --- |
| Soglia netto >= 1 per i pulsanti (entrambi) | ACCOLTO | pezzi interi `cart_add.aspx.vb:373`; minimi e multipli dell'offerta non impongono un minimo d'acquisto |
| H1 deve solo togliere pulsanti (Opus BLOCCANTE, ChatGPT controesempio G=0 I=-1) | ACCOLTO | `Default.aspx.vb:1121-1122`: resta `Giacenza <= 0 OrElse`, sostituito solo `Not IsAvailable` con `AvailableQty < 1D`; nessuna riga oggi informativa diventa acquistabile |
| H2 confronto `AvailableQty >= 1D` (entrambi) | ACCOLTO | riduce soltanto; unico consumatore `CompareCommercialSnapshotHandler.vb:188` -> `keepstore-product.js:1062` |
| Identita stock TCId 0 (ChatGPT BLOCCANTE, Opus CONSIGLIATO) | SCARTATO come bloccante | H2 riduce soltanto; 0 righe TCId 0 sul LAB; residuo nella nuova riga di registro |
| Ripristino LAB (ChatGPT BLOCCANTE) | ACCOLTO in forma di prova | ripristino prima della chiusura del browser, riga intera confrontata (Giacenza, Impegnata, Disponibilita, InOrdine), stop se trigger presenti; in piu UUID e colonne `ON UPDATE` (Opus c3/c4) |
| Oracolo comportamentale e confine 1 (ChatGPT) | ACCOLTO | casi LAB netto 0,5 e 0,99999 (nessun pulsante) e 1 (pulsante); mutanti nel browser sul LAB |
| Controllo positivo instabile (entrambi) | ACCOLTO | con netto 1 basta il pulsante su una scheda dell'articolo in qualunque fascia; 18503 senza offerta (`07-controlli.sql`) |
| Soglia in `AvailabilityDisplayHelper` (testi «Disponibile», dati strutturati, file catalogo) | RIMANDATO | altra famiglia (SEO, file catalogo): riga di registro AVAILABILITY-FRACTION-TEXT-1A; limite: con 0,5 pezzi l'ospite legge «Disponibile» senza pulsante |
| HOME che somma magazzini e varianti, anteprima HOME senza `data-ks-purchasable`, wishlist sempre acquistabile | RIMANDATO | riga di registro COMPARE-HOME-FRACTION-BUY-2A; oggi nessun caso (02-magazzini) |
| Aggiunta successiva con netto 1,5 e un pezzo nel carrello | SCARTATO | comune a tutte le superfici, il carrello lo spiega |

Piano: `Default.aspx.vb` (riga del flag informativo), `App_Code/CompareCommercialSnapshotProvider.vb` (booleano dell'elemento). Nessun cambio a JS, JSON, CSS.
Manifest: questi due file, `Tools/Test-CompareHomeFractionBuy.ps1` (nuovo), registro, Masterplan, `docs/decisioni/COMPARE-HOME-FRACTION-BUY-1A.md`.
Oracolo: sorgente (regole normalizzate negli spazi) + LAB 1280 con scrittura di prova ripristinata: netto 0,5 e 0,99999 -> scheda «In arrivo» senza pulsanti e confronto senza «Aggiungi» con dati verificati; netto 1 -> pulsante; articolo di controllo 20063 sempre con «Aggiungi»; riga ripristinata identica.
Mutazioni: M01 HOME soglia `<= 0D`, M02 HOME `IsAvailable`, M03 HOME `OrElse` sul gruppo, M04 confronto `IsAvailable`, M05 confronto `> 0D`, M06 guardia `Giacenza <= 0` tolta; nel browser M04 e M01 sul LAB.
Limiti: dati frazionari solo simulati sul LAB; un solo articolo, nessuna variante; testo di disponibilita invariato (riga di registro); nessun lettore di schermo.

## Esito

A, SOURCE (06/12/2026). `Tools/Test-CompareHomeFractionBuy.ps1` rosso sulla stable 8fb9da48 (2 controlli di sorgente, HOME e confronto con netto 0,5), verde dopo: 8 controlli di sorgente con 6 mutanti, 23 nel LAB a 1280 con la riga ripristinata identica; mutanti con soglia > 0 respinti nel browser (netto 0,5 e 0,99999). Test correlati senza fallimenti nuovi (`Test-HomeCardsParity`, `Test-HomePriceDisplay`, `Test-HomeDeadCode`; `Test-HomeCommercialMerchandising`, `Test-HomeCatalogDiscovery`, `Test-CatalogPdpShoppingContinuity` fallimenti noti). Non pubblicato: file `Default.aspx.vb`, `App_Code/CompareCommercialSnapshotProvider.vb`. Residui: COMPARE-HOME-FRACTION-BUY-2A, AVAILABILITY-FRACTION-TEXT-1A.
