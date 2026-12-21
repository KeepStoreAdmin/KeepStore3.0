# Decisione BANNER-UNICO-1A — una sola gestione banner e tre posizioni banner sul sito

Progetto, livello L. ChatGPT GPT-6.3 Astra xhigh, revisore Opus 5.5 xhigh, esecutore Fable 5.2. Data: 21/12/2026.
Questo file è il **contratto comune** fra sito, database e gestionale. Il dettaglio delle revisioni sta in `.ai-review/BANNER-UNICO-1A/` (locale).

## Richiesta del PO
Una sola maschera del gestionale (`frmBannerV2`, tabella `bannerv2`) per banner e slide, al posto di due o tre; tre posizioni banner sul sito, una nel carrello, con misure scelte sugli studi attuali. Il 21/12/2026 il PO ha aggiunto: i dati vecchi di banner e slideshow non vanno salvati («posso fare tutto da zero») e vanno gestite azienda 1 e azienda 2.

## 1. Posizioni
| `Posizione` | Nome | Dove | Immagine computer | Immagine telefono | Mostrati |
|---|---|---|---|---|---|
| 3 | Slide HOME | carosello in alto (esiste già) | 1200x560 | la stessa | tutti quelli visibili, nell'ordine (limite 24); oltre 5 la maschera avvisa |
| 4 | HOME coppia | sezione propria sotto lo slide, due riquadri affiancati; su telefono uno sotto l'altro | 600x300 | la stessa | i primi 2 |
| 5 | HOME fascia | sezione propria dopo la guida agli acquisti | 1200x300 | 800x400 | il primo |
| 6 | Carrello | fascia in fondo al primo passo del carrello, dopo i pulsanti, e a carrello vuoto; mai in spedizione, pagamento e conferma | 1200x150 | 800x200 | il primo |

- I codici 1 e 2 non si riusano (significati vecchi).
- Nessun banner in catalogo, scheda prodotto e checkout: gli studi (Baymard 2014-2026, NN/g 2026) li sconsigliano.
- Un banner di posizione 4 non diventa mai una slide. Senza slide la HOME mostra l'introduzione come oggi.
- Ogni riga vale per una sola azienda (`AziendeId`): il sito legge solo quelle dell'azienda risolta per la richiesta.

## 2. Database (task `BANNER-UNICO-DB-1A`)
Si estende `bannerv2`; nessuna tabella nuova. Script unico, solo su `taikun` come `ks_taikun`, eseguito dal PO; gli altri database li allinea Enzo.

Colonne nuove, in fondo alla tabella:
| Nome | Tipo | NULL | Predefinito | Significato |
|---|---|---|---|---|
| `Abilitato` | tinyint(1) | no | 1 | 0 = il banner non si mostra |
| `DataInizio` | date | sì | NULL | primo giorno di pubblicazione; NULL = da subito |
| `DataFine` | date | sì | NULL | ultimo giorno compreso; NULL = senza scadenza |
| `ImmagineMobile` | varchar(300) | sì | NULL | nome del file per il telefono, nella cartella `banner` |

Vista `vbannersito` (una sola regola per sito e gestionale; date sul giorno del server del database, `CURDATE()`):
- colonne: `ID`, `AziendeId`, `Posizione`, `Ordinamento` (NULL = 0), `Descrizione`, `Immagine`, `ImmagineMobile`, `Link`, `Target`, `Abilitato`, `DataInizio`, `DataFine`, `Stato`, `Visibile`;
- `Stato`, in ordine di precedenza: `disabilitato` (`Abilitato=0`), `scaduto` (`DataFine` passata, oppure `DataFine` prima di `DataInizio`), `programmato` (`DataInizio` futura), `attivo`;
- `Visibile` = 1 solo se `Stato='attivo'`.
- Ordine di lettura: `Ordinamento`, poi `ID` decrescente.

Routine:
- `NewbannerV2`, `ModbannerV2`, `DelbannerV2`: stessa firma di oggi. Si corregge solo `NewbannerV2`, che oggi restituisce l'ultimo id della tabella `banner` invece dell'id inserito.
- Nuove: `NewBannerSito` (`parAziendeId`, `parPosizione`, `parOrdinamento`, `parDescrizione`, `parImmagine`, `parLink`, `parTarget`, `parAbilitato`, `parDataInizio`, `parDataFine`, `parImmagineMobile`, OUT `parRetVal`) e `ModBannerSito` (gli stessi, con `parId` prima di `parRetVal`). Non toccano `Html` e `Coupon`. La firma definitiva, con i tipi, la fissa il task del database.
- Lo script scrive anche le righe delle due routine nuove in `sysparametristored`, col formato di `AggiornaDb`.

Non si toccano e non si cancellano: `banner`, `slideshows`, `slideshows_parts`, `slideshow_new`, `pubblicita`, `pubblicitav2`, `pubblicita_aziende`, `pubblicita_click`. Il sito smette di leggere `slideshows`.

Gate prima dell'esecuzione su `taikun`: prova sul LAB dello script e banco del gestionale sul LAB con la maschera di oggi sullo schema esteso (nuovo, modifica, elimina, righe di posizione 4, 5, 6).

## 3. Sito
- `SITE-BANNER-SLOTS-1A`: lettura unica da `vbannersito` (`Visibile=1`, azienda risolta) in `App_Code`; HOME posizioni 3, 4, 5. Se la vista non esiste (errore MySQL 1146: database non ancora allineato) il sito legge come oggi; su ogni altro errore non mostra banner. Nessuna cache permanente dello schema.
- `SITE-BANNER-CART-1A`: posizione 6, solo immagine e link, nessun comando né postback.
- Per tutte: copia leggera `light/<impronta>.jpg` anche per `ImmagineMobile`, `<picture>` con larghezza e altezza dichiarate per entrambe le immagini, `loading="lazy"` sotto la piega, `Target` rispettato (`_blank` esterno, `_parent` interno, `_self` nessun link), `Descrizione` come testo alternativo.
- Fuori dal progetto: contatori di click e impressioni, pubblico per listino, condizioni sul totale del carrello, testo HTML sopra l'immagine.

## 4. Gestionale (task `GESTIONALE-BANNER-UNICO-1A`, sessione del gestionale)
Una sola maschera `frmBannerV2`:
- griglia letta da `vbannersito`, raggruppata per azienda e posizione, con `Stato` (dal database, non ricalcolato) e anteprima; filtro per azienda;
- posizione scelta fra 3, 4, 5, 6 con nome e misura; al caricamento controllo della misura (rapporto della posizione) con avviso;
- campi: Azienda, Posizione, Ordinamento, Abilitato, DataInizio, DataFine, Immagine, ImmagineMobile (obbligatoria per 5 e 6), Descrizione (obbligatoria), Link e tipo di link;
- «Duplica» anche verso l'altra azienda;
- avviso quando i banner visibili superano quelli mostrati dal sito (5 consigliati per la 3; 2; 1; 1);
- copia leggera per entrambe le immagini (`CopiaLeggera.vb`, KeepStoreRepo#15);
- salvataggio con `NewBannerSito` e `ModBannerSito`;
- escono dalla maschera: campo Html e «Test html», pannelli del vecchio layout, scheda Pubblicità; `frmSlideShow` e `frmBanner` escono dal menu. Codice, colonne e tabelle restano.

## 5. Ordine
1. Database sul LAB, banco del gestionale, poi `taikun`.
2. Sito pubblicato (azienda 1 e azienda 2).
3. Maschera nuova rilasciata; solo dopo escono dal menu le maschere vecchie.

Sviluppo di sito e maschera in parallelo dopo il punto 1. Un sito non aggiornato ignora `Abilitato` e le date della posizione 3: per questo la maschera si rilascia dopo il sito.

## 6. Limiti
- La firma delle routine nelle installazioni dei clienti non è verificabile da qui.
- Le misure in pixel delle posizioni 5 e 6 e i pesi sono proposte: gli studi danno i criteri, non i numeri.
