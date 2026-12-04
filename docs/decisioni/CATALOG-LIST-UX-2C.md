# Decisione CATALOG-LIST-UX-2C (04/12/2026, base 7fd38fdd, livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Verificato da CODE sul codice e con un prototipo sul LAB (tondi spostati e CSS iniettati, nessun file toccato), 320/390/768/1280 x griglia, compatta, lista, lista compatta: fila fuori da `.box-infor-detail` = terza figlia di `.card-product-info` (griglia `!important` di `catalog-compact.css:46-50`, riga implicita in fondo, allineamento automatico); 3 tondi visibili, dentro la scheda, nessuno scorrimento orizzontale in tutte le 16 combinazioni; compatta a 320 = scheda 141 px, 3 tondi con gap 4 su una riga. Prova alternativa (fila dentro `.box-infor-detail`): +59/+62 irregolari e nascosta dal tema nella lista compatta (`styles.css:6204`) -> scartata.

| Punto | Esito | Prova / motivo |
| --- | --- | --- |
| A fila sotto il contenuto (C+O) | ACCOLTO | intero blocco `If RenderQuickActions` in `div.ks-card-secondary-actions`, ultima figlia di `.card-product-info`; `top-0 end-0` tolti; classi `js-*`, dati, `aria-label` invariati; gestori per `closest('.js-ks-*')` (`keepstore-product.js:727,787,1143`) |
| Geometria e costo (C+O BLOCCANTE) | ACCOLTO | gap 20 misurato: nella griglia predefinita `margin-top:-12px` (8 px dalla riga del carrello) = +52 per scheda (390: 4791 -> 5103, 320: +624, 1280: 3183 -> 3212); altre viste tengono la loro spaziatura (+52..+64): nessuna regola per larghezza che dipenda dai gap delle liste |
| Nessuna funzione nascosta (C+O BLOCCANTE) | ACCOLTO | niente regole di contenitore che nascondano; `flex-wrap:wrap`, gap 4 sotto 148 px di fila (141 misurato) |
| Vecchie regole sulla foto (O) | ACCOLTO: restano | servono a recenti server e scheda di riserva; override solo su `.ks-card-secondary-actions` con l'ID (posizione statica, riga, li visibili senza transizione da 1200, 44 px, icona 16, focus 3 px); `:765-768` resta (liste) |
| Titolo (C+O) | ACCOLTO | `#ksCatalogPage .ks-card-title` `#1F2933 !important` anche visited/hover/focus con sottolineatura: griglia, viste e recenti server e JS (14,8:1) |
| Tooltip a sinistra (C+O CONSIGLIATO) | ACCOLTO | solo CSS: sopra il tondo, centrato (`tooltip-left` viene dal `.vb`, non si tocca) |
| Colori forzati (O OPZIONALE) | ACCOLTO | bordo `ButtonText` dei tondi |
| Stampa (O OPZIONALE) | SCARTATO | il catalogo non ha regole di stampa; fuori dal meccanismo |
| Carrello rosso (C+O) | DECISO: invariato | gia azione principale 44 px nella riga della quantita, colore d'accento dell'azienda come in HOME |
| Recenti JS senza azioni (C+O, fatto 8 errato) | ACCOLTO | solo il titolo cambia per i recenti |
| Pin e mutanti M12 (C+O) | ACCOLTO | versione nuova in `articoli.aspx` per `catalog-ui.css`; pin allargati e mutanti `-2c` |
| Test-HomeRedesign2C L10, direzione di stile (O) | ACCOLTO | catalogo ora quasi nero; righe 22/49 aggiornate (resta blu solo la scheda prodotto fino a PDP-UX-2A) |
| `productFromNode` primo `[data-ks-id]` (O) | VERIFICATO | dopo lo spostamento e il carrello compatto con gli stessi attributi: stesso id; provato nel LAB |
| Icona scura sul tondo nero al passaggio (CODE, self-review) | ACCOLTO | misurato sul LAB: colore fissato batteva il bianco del tema; regola `:hover` bianca + L08 + mutante M08 |
| Altezza +52 (O, punto per il PO) | DECISO da CODE | conseguenza diretta di «pulsanti sotto il contenuto», come in HOME (+60 accettati); dichiarato nel report |

**Piano.** (1) `ProductCard.ascx`: blocco azioni spostato; (2) `catalog-ui.css`: blocco `KS-A04-CATALOG-LIST-UX-2C` (fila, tooltip, colori forzati, titolo); (3) `articoli.aspx`: versione; (4) test nuovo + pin; (5) direzione di stile e documenti.
**Manifest.** `Public/ui/controls/ProductCard.ascx`, `Public/assets/keepstore/css/catalog-ui.css`, `articoli.aspx`; `Tools/Test-CatalogListUx2C.ps1` (nuovo), `Test-HomeRedesign2C.ps1`, test con pin; `docs/KEEPSTORE_STYLE_DIRECTION_2026_11_19.md`, registro, Masterplan, decisione.
**Oracolo e mutazioni.** Sorgente: ul fuori dalla foto e dopo `.box-infor-detail`; CSS fila/visibilita/44/titolo/tooltip; versione. Mutanti: ul rimessa sulla foto, ul dentro `.box-infor-detail`, visibilita da 1200 tolta, 44 px tolti, titolo limitato ad `article`, regola che nasconde Confronta, versione invariata. LAB 320/390/768/1024/1280 e viste: 3 tondi >= 44 visibili senza mouse e dentro la scheda, `elementFromPoint` sul tondo o un discendente, nessuno sopra la foto, nessuno scorrimento, titolo `rgb(31, 41, 51)` (anche al passaggio), carrello rosso nella riga quantita invariato, vista rapida apre la modale, confronta apre il pannello, preferiti stesso `href`, pagina 390 <= +320, 1280 <= +160, 320 <= +640.
**Successo.** Foto pulite, azioni raggiungibili senza mouse, titolo leggibile. **Limiti:** foto segnaposto sul LAB, iOS non provato, fogli di stile dei clienti (`Public/style/`, fuori repository) non verificabili sul titolo.
